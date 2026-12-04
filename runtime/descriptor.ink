module Ink.Web.Descriptor;
import "heap.ink" as h;
import "namespace.ink" as ns;
import "environment.ink" as e;
import "value.ink" as v;
import "completion.ink" as c;
import "equality.ink" as equality;

// Absence is distinct from a supplied false/undefined field.
record Descriptor { value:Option<v.Value>, writable:Option<Bool>, enumerable:Option<Bool>, configurable:Option<Bool>, getter:Option<v.Value>, setter:Option<v.Value>, }
record Defined { objects:List<h.Object>, accepted:Bool, failure:Option<c.Failure>, }
fn empty()->Descriptor {return Descriptor{value:None,writable:None,enumerable:None,configurable:None,getter:None,setter:None};}
fn accessor(desc:Descriptor)->Bool {return desc.getter!=None || desc.setter!=None;}
fn data(desc:Descriptor)->Bool {return desc.value!=None || desc.writable!=None;}
fn mixed(desc:Descriptor)->Bool {return accessor(desc) && data(desc);}
fn value_or(value:Option<v.Value>,fallback:v.Value)->v.Value {return value.fold(fn(value)=>value,fn(unit)=>fallback);}
fn bool_or(value:Option<Bool>,fallback:Bool)->Bool {return value.fold(fn(value)=>value,fn(unit)=>fallback);}
fn same(value:Option<v.Value>,current:v.Value)->Bool {return value.fold(fn(value)=>equality.same_value(value,current),fn(unit)=>true);}
fn captured(item:h.Property)->Descriptor {
    return Descriptor{value:if item.accessor {None} else {Some(item.value)},writable:if item.accessor {None} else {Some(item.writable)},
        enumerable:Some(item.enumerable),configurable:Some(item.configurable),
        getter:if item.accessor {Some(item.getter)} else {None},setter:if item.accessor {Some(item.setter)} else {None}};
}
fn merge(current:h.Property,desc:Descriptor)->h.Property {
    let change=(accessor(desc) && !current.accessor) || (data(desc) && current.accessor);
    let base=if change {h.Property{..h.data(current.key,v.Value.Undefined,false,current.enumerable,current.configurable),accessor:accessor(desc)}} else {current};
    return h.Property{..base,value:value_or(desc.value,base.value),writable:bool_or(desc.writable,base.writable),
        enumerable:bool_or(desc.enumerable,base.enumerable),configurable:bool_or(desc.configurable,base.configurable),
        getter:value_or(desc.getter,base.getter),setter:value_or(desc.setter,base.setter)};
}
fn compatible(current:h.Property,desc:Descriptor)->Bool {
    if current.configurable {return true;}
    if bool_or(desc.configurable,false) || desc.enumerable.fold(fn(value)=>value!=current.enumerable,fn(unit)=>false) {return false;}
    if (accessor(desc) || data(desc)) && accessor(desc)!=current.accessor {return false;}
    return if current.accessor {same(desc.getter,current.getter) && same(desc.setter,current.setter)} else {
        current.writable || (!bool_or(desc.writable,false) && same(desc.value,current.value))
    };
}
fn validate(key:h.Key,current:Option<h.Property>,extensible:Bool,desc:Descriptor)->Result<Option<h.Property>,c.Failure> {
    if mixed(desc) {return Err(c.Failure.InvalidState);}
    return current.fold(fn(item)=>if item.reserved {Err(c.Failure.Capability)} else {
        Ok(if compatible(item,desc) {Some(merge(item,desc))} else {None})
    },fn(unit)=>Ok(if extensible {Some(merge(h.data(key,v.Value.Undefined,false,false,false),desc))} else {None}));
}
fn rejected(objects:List<h.Object>)->Defined {return Defined{objects:objects,accepted:false,failure:None};}
fn failed(objects:List<h.Object>,error:c.Failure)->Defined {return Defined{objects:objects,accepted:false,failure:Some(error)};}
fn accepted(objects:List<h.Object>)->Defined {return Defined{objects:objects,accepted:true,failure:None};}
fn mutation(update:h.Mutation)->Defined {
    return update.failure.fold(fn(error)=>if error==c.Failure.Type {rejected(update.objects)} else {failed(update.objects,error)},fn(unit)=>accepted(update.objects));
}
fn namespace_compatible(current:h.Property,desc:Descriptor)->Bool {
    return !bool_or(desc.configurable,false) && bool_or(desc.enumerable,true) && !accessor(desc) && bool_or(desc.writable,true) && same(desc.value,current.value);
}
fn define_namespace(objects:List<h.Object>,environments:List<e.Environment>,id:u64,key:h.Key,desc:Descriptor)->Defined {
    return ns.own(objects,environments,v.Value.Object(id),key).fold(fn(current)=>current.fold(fn(item)=>
        if item.live!=None {if namespace_compatible(item,desc) {accepted(objects)} else {rejected(objects)}} else {
            if compatible(item,desc) {accepted(objects)} else {rejected(objects)}
        },fn(unit)=>rejected(objects)),fn(error)=>failed(objects,error));
}
fn virtual(object:h.Object,key:h.Key)->Bool {
    return object.boxed.fold(fn(value)=>match value {
        v.Value.Text(s)=>h.string_own(s,key)!=None,v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(b)=>false,
        v.Value.Number(n)=>false,v.Value.BigInteger(n)=>false,v.Value.Symbol(id)=>false,v.Value.Object(id)=>false,
    },fn(unit)=>false);
}
fn store(objects:List<h.Object>,id:u64,object:h.Object,item:h.Property)->Defined {
    if virtual(object,item.key) {return accepted(objects);}
    let found=h.find(object.properties,item.key);
    let properties=found.slot.fold(fn(slot)=>buffer(object.properties).set(slot,item).freeze(),fn(unit)=>object.properties.concat([item]));
    return accepted(h.replace(objects,id,h.Object{..object,properties:properties}));
}
fn apply(objects:List<h.Object>,id:u64,object:h.Object,item:h.Property)->Defined {
    if object.array_exotic && h.named(item.key,[108,101,110,103,116,104]) {
        return match item.value {
            v.Value.Number(n)=>mutation(h.array_number(objects,id,object,item.value,item.writable)),
            v.Value.Undefined=>failed(objects,c.Failure.InvalidState),v.Value.Null=>failed(objects,c.Failure.InvalidState),v.Value.Boolean(b)=>failed(objects,c.Failure.InvalidState),
            v.Value.BigInteger(n)=>failed(objects,c.Failure.InvalidState),v.Value.Text(s)=>failed(objects,c.Failure.InvalidState),v.Value.Symbol(id)=>failed(objects,c.Failure.InvalidState),v.Value.Object(id)=>failed(objects,c.Failure.InvalidState),
        };
    }
    let updated=store(objects,id,object,item);
    return if object.array_exotic {mutation(h.array_extend(h.Mutation{objects:updated.objects,failure:None},id,h.array_index(item.key)))} else {updated};
}
// Array length values must already have undergone both observable conversions.
fn define_object(objects:List<h.Object>,id:u64,object:h.Object,key:h.Key,desc:Descriptor)->Defined {
    if object.array_exotic && h.array_index(key).fold(fn(index)=>index>=h.array_size(object) && !h.array_writable(object),fn(unit)=>false) {return rejected(objects);}
    return validate(key,h.own_object(object,key),object.extensible,desc).fold(fn(item)=>item.fold(fn(item)=>apply(objects,id,object,item),fn(unit)=>rejected(objects)),fn(error)=>failed(objects,error));
}
fn define(objects:List<h.Object>,environments:List<e.Environment>,id:u64,key:h.Key,desc:Descriptor)->Defined {
    return h.object(objects,id).fold(fn(object)=>if object.module_namespace {define_namespace(objects,environments,id,key,desc)} else {
        if h.reserved(id,key) && h.own_object(object,key)==None {failed(objects,c.Failure.Capability)} else {define_object(objects,id,object,key,desc)}
    },fn(error)=>failed(objects,error));
}
fn field(index:u32)->h.Key {
    return h.Key.Text(if index==0 {[101,110,117,109,101,114,97,98,108,101]} else {if index==1 {[99,111,110,102,105,103,117,114,97,98,108,101]} else {
        if index==2 {[118,97,108,117,101]} else {if index==3 {[119,114,105,116,97,98,108,101]} else {if index==4 {[103,101,116]} else {[115,101,116]}}}
    }});
}
fn set(desc:Descriptor,index:u32,value:v.Value)->Descriptor {
    if index==0 {return Descriptor{..desc,enumerable:Some(v.truthy(value))};}
    if index==1 {return Descriptor{..desc,configurable:Some(v.truthy(value))};}
    if index==2 {return Descriptor{..desc,value:Some(value)};}
    if index==3 {return Descriptor{..desc,writable:Some(v.truthy(value))};}
    return if index==4 {Descriptor{..desc,getter:Some(value)}} else {Descriptor{..desc,setter:Some(value)}};
}
