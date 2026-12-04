module Ink.Web.Namespace;
import "heap.ink" as h;
import "environment.ink" as e;
import "value.ink" as v;
import "completion.ink" as c;
import "equality.ink" as equality;

fn allocate(objects:List<h.Object>)->h.Allocated {
    return h.allocate(objects,h.Object{..h.empty(),extensible:false,module_namespace:true,properties:[
        h.data(h.Key.Symbol(1),v.Value.Text([77,111,100,117,108,101]),false,false,false)]});
}
// Linker-only installation before evaluation. Source [[DefineOwnProperty]] goes
// through define below and cannot install or replace these cell references.
fn expose(objects:List<h.Object>,id:u64,key:h.Key,reference:e.Reference)->h.Mutation {
    return h.object(objects,id).fold(fn(object)=>if !object.module_namespace || h.own(object.properties,key)!=None {
        h.reject(objects,c.Failure.InvalidState)
    } else {h.Mutation{objects:h.replace(objects,id,h.Object{..object,properties:object.properties.concat([
        h.Property{..h.data(key,v.Value.Undefined,true,true,false),live:Some(reference)}])}),failure:None}},
        fn(error)=>h.reject(objects,error));
}
fn property(environments:List<e.Environment>,item:h.Property)->Result<h.Property,c.Failure> {
    return item.live.fold(fn(reference)=>e.get_direct(environments,reference).map(fn(value)=>h.Property{..item,value:value}),fn(unit)=>Ok(item));
}
fn found(environments:List<e.Environment>,item:Option<h.Property>)->Result<Option<h.Property>,c.Failure> {
    return item.fold(fn(value)=>property(environments,value).map(fn(value)=>Some(value)),fn(unit)=>Ok(None));
}
fn own(objects:List<h.Object>,environments:List<e.Environment>,base:v.Value,key:h.Key)->Result<Option<h.Property>,c.Failure> {
    return h.own_value(objects,base,key).fold(fn(item)=>found(environments,item),fn(error)=>Err(error));
}
// The linker installs export strings in UTF-16 order; symbols follow them even
// though @@toStringTag was allocated before the live export properties.
fn own_keys(objects:List<h.Object>,id:u64)->Result<List<h.Key>,c.Failure> {
    return h.object(objects,id).fold(fn(object)=>if object.module_namespace {Ok(ordered_keys(object.properties))} else {Err(c.Failure.Capability)},fn(error)=>Err(error));
}
fn symbolic(key:h.Key)->Bool {return match key {h.Key.Text(s)=>false,h.Key.Symbol(id)=>true};}
fn ordered_keys(properties:List<h.Property>)->List<h.Key> {
    let empty:List<h.Key>=[];
    let strings=foldl(properties,empty,fn(item)=>fn(keys)=>if !symbolic(item.key) {keys.concat([item.key])} else {keys});
    let symbols=foldl(properties,empty,fn(item)=>fn(keys)=>if symbolic(item.key) {keys.concat([item.key])} else {keys});
    return strings.concat(symbols);
}
// Full descriptors used by the current class-field/receiver operations. Partial
// descriptors from Object/Reflect APIs need their own presence-bit machinery.
fn define_existing(objects:List<h.Object>,item:h.Property,current:h.Property)->h.Mutation {
    let allowed=if current.live!=None {!item.configurable && item.enumerable && !item.accessor && item.writable && equality.same_value(item.value,current.value)} else {
        !item.configurable && item.enumerable==current.enumerable && !item.accessor && !item.writable && equality.same_value(item.value,current.value)
    };
    return if allowed {h.Mutation{objects:objects,failure:None}} else {h.reject(objects,c.Failure.Type)};
}
fn define(objects:List<h.Object>,environments:List<e.Environment>,id:u64,item:h.Property)->h.Mutation {
    return h.object(objects,id).fold(fn(object)=>if object.module_namespace {
        own(objects,environments,v.Value.Object(id),item.key).fold(fn(current)=>
            current.fold(fn(current)=>define_existing(objects,item,current),fn(unit)=>h.reject(objects,c.Failure.Type)),fn(error)=>h.reject(objects,error))
    } else {h.define(objects,id,item)},fn(error)=>h.reject(objects,error));
}
fn field(objects:List<h.Object>,environments:List<e.Environment>,receiver:v.Value,key:h.Key,value:v.Value)->h.Mutation {
    return match receiver {
        v.Value.Object(id)=>define(objects,environments,id,h.data(key,value,true,true,true)),
        v.Value.Undefined=>h.reject(objects,c.Failure.Type),v.Value.Null=>h.reject(objects,c.Failure.Type),v.Value.Boolean(b)=>h.reject(objects,c.Failure.Type),
        v.Value.Number(n)=>h.reject(objects,c.Failure.Type),v.Value.BigInteger(n)=>h.reject(objects,c.Failure.Type),v.Value.Text(s)=>h.reject(objects,c.Failure.Type),v.Value.Symbol(id)=>h.reject(objects,c.Failure.Type),
    };
}
