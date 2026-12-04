module Ink.Web.Classes;
import "heap.ink" as h;
import "value.ink" as v;
import "completion.ink" as c;

// Class setup and descriptors are ordinary library code, independent of targets.
fn mark_at(objects:List<h.Object>,id:u64,object:h.Object,closure:h.Closure)->h.Mutation {
    let properties=object.properties.map(fn(p)=>if h.named(p.key,[112,114,111,116,111,116,121,112,101]) {h.Property{..p,writable:false}} else {p});
    let home=h.own(properties,h.Key.Text([112,114,111,116,111,116,121,112,101])).fold(fn(p)=>h.identity(p.value),fn(unit)=>None);
    return h.Mutation{objects:h.replace(objects,id,h.Object{..object,properties:properties,call:Some(h.Closure{..closure,class_constructor:true,home:home})}),failure:None};
}
fn mark(objects:List<h.Object>,value:v.Value)->h.Mutation {
    return match value {
        v.Value.Object(id)=>h.object(objects,id).fold(fn(object)=>object.call.fold(fn(closure)=>mark_at(objects,id,object,closure),
            fn(unit)=>h.reject(objects,c.Failure.InvalidState)),fn(error)=>h.reject(objects,error)),
        v.Value.Undefined=>h.reject(objects,c.Failure.InvalidState),v.Value.Null=>h.reject(objects,c.Failure.InvalidState),v.Value.Boolean(b)=>h.reject(objects,c.Failure.InvalidState),
        v.Value.Number(n)=>h.reject(objects,c.Failure.InvalidState),v.Value.Text(s)=>h.reject(objects,c.Failure.InvalidState),v.Value.BigInteger(n)=>h.reject(objects,c.Failure.InvalidState),v.Value.Symbol(id)=>h.reject(objects,c.Failure.InvalidState),
    };
}
fn prototype(objects:List<h.Object>,value:v.Value)->Result<v.Value,c.Failure> {
    return match value {
        v.Value.Object(id)=>h.get(objects,id,[112,114,111,116,111,116,121,112,101]),
        v.Value.Undefined=>Err(c.Failure.InvalidState),v.Value.Null=>Err(c.Failure.InvalidState),v.Value.Boolean(b)=>Err(c.Failure.InvalidState),
        v.Value.Number(n)=>Err(c.Failure.InvalidState),v.Value.Text(s)=>Err(c.Failure.InvalidState),v.Value.BigInteger(n)=>Err(c.Failure.InvalidState),v.Value.Symbol(id)=>Err(c.Failure.InvalidState),
    };
}
fn define_at(objects:List<h.Object>,id:u64,object:h.Object,key:h.Key,method:v.Value,kind:u32)->h.Mutation {
    let previous=h.own(object.properties,key).fold(fn(p)=>if p.accessor {p} else {h.accessor(key,v.Value.Undefined,v.Value.Undefined)},fn(unit)=>h.accessor(key,v.Value.Undefined,v.Value.Undefined));
    let descriptor=if kind==0 {h.data(key,method,true,false,true)} else {
        if kind==1 {h.Property{..previous,getter:method,enumerable:false}} else {h.Property{..previous,setter:method,enumerable:false}}
    };
    let home=h.set_home(objects,method,v.Value.Object(id));
    return home.failure.fold(fn(error)=>home,fn(unit)=>h.define(home.objects,id,descriptor));
}
fn define(objects:List<h.Object>,owner:v.Value,key:h.Key,method:v.Value,kind:u32)->h.Mutation {
    return match owner {
        v.Value.Object(id)=>h.object(objects,id).fold(fn(object)=>define_at(objects,id,object,key,method,kind),fn(error)=>h.reject(objects,error)),
        v.Value.Undefined=>h.reject(objects,c.Failure.InvalidState),v.Value.Null=>h.reject(objects,c.Failure.InvalidState),v.Value.Boolean(b)=>h.reject(objects,c.Failure.InvalidState),
        v.Value.Number(n)=>h.reject(objects,c.Failure.InvalidState),v.Value.Text(s)=>h.reject(objects,c.Failure.InvalidState),v.Value.BigInteger(n)=>h.reject(objects,c.Failure.InvalidState),v.Value.Symbol(id)=>h.reject(objects,c.Failure.InvalidState),
    };
}
fn register_at(objects:List<h.Object>,id:u64,object:h.Object,element:h.ClassElement,static:Bool)->h.Mutation {
    let updated=if static {h.Object{..object,static_elements:object.static_elements.concat([element])}} else {h.Object{..object,instance_elements:object.instance_elements.concat([element])}};
    let home:Result<v.Value,c.Failure>=if static {Ok(v.Value.Object(id))} else {prototype(objects,v.Value.Object(id))};
    return home.fold(fn(owner)=>register_home(objects,id,updated,element.initializer,owner),fn(error)=>h.reject(objects,error));
}
fn register_home(objects:List<h.Object>,id:u64,object:h.Object,initializer:v.Value,owner:v.Value)->h.Mutation {
    let home=h.set_home(objects,initializer,owner);
    return home.failure.fold(fn(error)=>home,fn(unit)=>h.Mutation{objects:h.replace(home.objects,id,object),failure:None});
}
fn inherit_at(objects:List<h.Object>,id:u64,object:h.Object,parent:v.Value,prototype_parent:v.Value)->h.Mutation {
    return object.call.fold(fn(closure)=>prototype(objects,v.Value.Object(id)).fold(fn(proto)=>h.identity(proto).fold(fn(proto_id)=>h.object(objects,proto_id).fold(fn(p)=>
        h.Mutation{objects:h.replace(h.replace(objects,proto_id,h.Object{..p,prototype:h.identity(prototype_parent)}),id,
            h.Object{..object,prototype:Some(h.identity(parent).fold(fn(id)=>id,fn(unit)=>1)),call:Some(h.Closure{..closure,derived_constructor:true})}),failure:None},
        fn(error)=>h.reject(objects,error)),fn(unit)=>h.reject(objects,c.Failure.InvalidState)),fn(error)=>h.reject(objects,error)),fn(unit)=>h.reject(objects,c.Failure.InvalidState));
}
fn inherit(objects:List<h.Object>,value:v.Value,parent:v.Value,prototype_parent:v.Value)->h.Mutation {
    return h.identity(value).fold(fn(id)=>h.object(objects,id).fold(fn(object)=>inherit_at(objects,id,object,parent,prototype_parent),fn(error)=>h.reject(objects,error)),fn(unit)=>h.reject(objects,c.Failure.InvalidState));
}
fn register(objects:List<h.Object>,owner:v.Value,element:h.ClassElement,static:Bool)->h.Mutation {
    return match owner {
        v.Value.Object(id)=>h.object(objects,id).fold(fn(object)=>register_at(objects,id,object,element,static),fn(error)=>h.reject(objects,error)),
        v.Value.Undefined=>h.reject(objects,c.Failure.InvalidState),v.Value.Null=>h.reject(objects,c.Failure.InvalidState),v.Value.Boolean(b)=>h.reject(objects,c.Failure.InvalidState),
        v.Value.Number(n)=>h.reject(objects,c.Failure.InvalidState),v.Value.Text(s)=>h.reject(objects,c.Failure.InvalidState),v.Value.BigInteger(n)=>h.reject(objects,c.Failure.InvalidState),v.Value.Symbol(id)=>h.reject(objects,c.Failure.InvalidState),
    };
}
fn elements(objects:List<h.Object>,owner:v.Value,static:Bool)->List<h.ClassElement> {
    return match owner {
        v.Value.Object(id)=>h.object(objects,id).fold(fn(object)=>if static {object.static_elements} else {object.instance_elements},fn(error)=>[]),
        v.Value.Undefined=>[],v.Value.Null=>[],v.Value.Boolean(b)=>[],v.Value.Number(n)=>[],v.Value.Text(s)=>[],v.Value.BigInteger(n)=>[],v.Value.Symbol(id)=>[],
    };
}
fn field(objects:List<h.Object>,receiver:v.Value,key:h.Key,value:v.Value)->h.Mutation {
    return match receiver {
        v.Value.Object(id)=>h.define(objects,id,h.data(key,value,true,true,true)),
        v.Value.Undefined=>h.reject(objects,c.Failure.InvalidState),v.Value.Null=>h.reject(objects,c.Failure.InvalidState),v.Value.Boolean(b)=>h.reject(objects,c.Failure.InvalidState),
        v.Value.Number(n)=>h.reject(objects,c.Failure.InvalidState),v.Value.Text(s)=>h.reject(objects,c.Failure.InvalidState),v.Value.BigInteger(n)=>h.reject(objects,c.Failure.InvalidState),v.Value.Symbol(id)=>h.reject(objects,c.Failure.InvalidState),
    };
}
