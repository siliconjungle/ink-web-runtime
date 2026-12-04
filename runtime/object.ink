module Ink.Web.Object;
import "heap.ink" as h;
import "namespace.ink" as ns;
import "descriptor.ink" as d;
import "value.ink" as v;
import "completion.ink" as c;
import "word-text.ink" as word_text;
import "text.ink" as utf16;

record Indexed { key:h.Key, index:u32, }
record Partition { zero:Buffer<Indexed>, one:Buffer<Indexed>, }
fn key(index:u32)->h.Key {return h.Key.Text(word_text.render(word_widen_u32_to_u64(index)));}
fn key_value(key:h.Key)->v.Value {return match key {h.Key.Text(s)=>v.Value.Text(s),h.Key.Symbol(id)=>v.Value.Symbol(id)};}
fn boxed_text(object:h.Object)->List<u32> {
    return object.boxed.fold(fn(value)=>match value {
        v.Value.Text(s)=>s,v.Value.Undefined=>[],v.Value.Null=>[],v.Value.Boolean(b)=>[],v.Value.Number(n)=>[],v.Value.BigInteger(n)=>[],v.Value.Symbol(id)=>[],v.Value.Object(id)=>[],
    },fn(unit)=>[]);
}
fn virtual_keys(object:h.Object)->List<h.Key> {
    let empty:Buffer<h.Key>=buffer([]);
    let text=boxed_text(object);
    let indices=repeat_until(length(text),empty,fn(keys)=>false,fn(index)=>fn(keys)=>keys.push(key(index))).freeze();
    return if object.boxed.fold(fn(value)=>v.kind(value)==5,fn(unit)=>false) {indices.concat([h.Key.Text([108,101,110,103,116,104])])} else {indices};
}
fn all_keys(object:h.Object)->List<h.Key> {
    let base=virtual_keys(object);
    let initial:Buffer<h.Key>=buffer(base);
    return foldl(object.properties,initial,fn(item)=>fn(keys)=>if d.virtual(object,item.key) {keys} else {keys.push(item.key)}).freeze();
}
fn partition(item:Indexed,bit:u32,state:Partition)->Partition {
    return if rem_or(wrapping_shr(item.index,bit),2,0)==0 {Partition{..state,zero:state.zero.push(item)}} else {Partition{..state,one:state.one.push(item)}};
}
fn radix(items:List<Indexed>,bit:u32)->List<Indexed> {
    let zero:Buffer<Indexed>=buffer([]);
    let one:Buffer<Indexed>=buffer([]);
    let split=foldl(items,Partition{zero:zero,one:one},fn(item)=>fn(state)=>partition(item,bit,state));
    return split.zero.freeze().concat(split.one.freeze());
}
fn ordinary_keys(object:h.Object)->List<h.Key> {
    let keys=all_keys(object);
    let initial:Buffer<Indexed>=buffer([]);
    let indices=foldl(keys,initial,fn(key)=>fn(items)=>h.array_index(key).fold(fn(index)=>items.push(Indexed{key:key,index:index}),fn(unit)=>items)).freeze();
    let sorted=repeat_until(32,indices,fn(items)=>false,fn(bit)=>fn(items)=>radix(items,bit));
    let empty_strings:Buffer<h.Key>=buffer([]);
    let strings=foldl(keys,empty_strings,fn(key)=>fn(items)=>if !ns.symbolic(key) && h.array_index(key)==None {items.push(key)} else {items}).freeze();
    let empty_symbols:Buffer<h.Key>=buffer([]);
    let symbols=foldl(keys,empty_symbols,fn(key)=>fn(items)=>if ns.symbolic(key) {items.push(key)} else {items}).freeze();
    return sorted.map(fn(item)=>item.key).concat(strings).concat(symbols);
}
fn own_keys(objects:List<h.Object>,id:u64)->Result<List<h.Key>,c.Failure> {
    // The original partial intrinsic prototypes still have virtual reserved
    // members. Never silently omit those members from reflection results.
    if id>=1 && id<=12 && id!=11 {return Err(c.Failure.Capability);}
    return h.object(objects,id).fold(fn(object)=>if object.module_namespace {ns.own_keys(objects,id)} else {Ok(ordinary_keys(object))},fn(error)=>Err(error));
}
// For-In needs string-key descriptors only, so known non-enumerable virtual
// intrinsic members can shadow ancestor names without granting value access.
// Public own_keys retains its explicit incomplete-intrinsic reflection guard.
fn enumeration_ordinary(object:h.Object,id:u64)->List<h.Key> {
    let metadata=foldl(h.reserved_names(id),object,fn(name)=>fn(object)=>
            if h.own_object(object,h.Key.Text(utf16.code_units(name)))!=None {object} else {
                h.Object{..object,properties:object.properties.concat([h.Property{..h.property(utf16.code_units(name),v.Value.Undefined,true,false,true),reserved:true}])}
            });
    return ordinary_keys(metadata);
}
fn enumeration_keys(objects:List<h.Object>,id:u64)->Result<List<h.Key>,c.Failure> {
    return h.object(objects,id).fold(fn(object)=>if object.module_namespace {ns.own_keys(objects,id)} else {Ok(enumeration_ordinary(object,id))},fn(error)=>Err(error));
}
fn value_array(objects:List<h.Object>,values:List<v.Value>)->h.Allocated {
    let base=h.array_object(length(values),12);
    let initial:Buffer<h.Property>=buffer(base.properties);
    let properties=repeat_until(length(values),initial,fn(properties)=>false,fn(index)=>fn(properties)=>
        properties.push(h.data(key(index),values.at_or(index,v.Value.Undefined),true,true,true))).freeze();
    return h.allocate(objects,h.Object{..base,properties:properties});
}
fn descriptor(objects:List<h.Object>,item:h.Property)->h.Allocated {
    let shape=if item.accessor {[
        h.property([103,101,116],item.getter,true,true,true),h.property([115,101,116],item.setter,true,true,true)]} else {[
        h.property([118,97,108,117,101],item.value,true,true,true),h.property([119,114,105,116,97,98,108,101],v.Value.Boolean(item.writable),true,true,true)]};
    return h.allocate(objects,h.Object{..h.empty(),prototype:Some(0),properties:shape.concat([
        h.property([101,110,117,109,101,114,97,98,108,101],v.Value.Boolean(item.enumerable),true,true,true),
        h.property([99,111,110,102,105,103,117,114,97,98,108,101],v.Value.Boolean(item.configurable),true,true,true)])});
}
fn prevent_extensions(objects:List<h.Object>,id:u64)->d.Defined {
    return h.object(objects,id).fold(fn(object)=>d.accepted(h.replace(objects,id,h.Object{..object,extensible:false})),fn(error)=>d.failed(objects,error));
}
fn set_prototype(objects:List<h.Object>,id:u64,parent:Option<u64>)->d.Defined {
    return h.object(objects,id).fold(fn(object)=>if object.prototype==parent {d.accepted(objects)} else {
        if !object.extensible || object.module_namespace || id==0 {d.rejected(objects)} else {
            h.prototype_search(objects,id,parent).fold(fn(cycle)=>if cycle {d.rejected(objects)} else {
                d.accepted(h.replace(objects,id,h.Object{..object,prototype:parent}))
            },fn(error)=>d.failed(objects,error))
        }
    },fn(error)=>d.failed(objects,error));
}
