module Ink.Web.Collection;
import "heap.ink" as h;
import "value.ink" as v;
import "text.ink" as text;
import "completion.ink" as c;
import "keyed-collection.ink" as keyed;
import "grouping.ink" as grouping;
import "object.ink" as object_ops;

record Intrinsics { map:u64, set:u64, map_prototype:u64, set_prototype:u64, map_iterator:u64, set_iterator:u64, }
record Realm { objects:List<h.Object>, intrinsics:Intrinsics, }
record Method { name:String, arity:u32, code:u32, }
fn function(objects:List<h.Object>,name:List<u32>,arity:u32,code:u32)->h.Allocated {
    let allocated=h.function(objects,code,0,name,arity,false,false,0,v.Value.Undefined);
    let object=allocated.objects.at_or(word_narrow_u64_to_u32(allocated.id),h.empty());
    let properties=[h.property(text.code_units("length"),v.Value.Number(f64_from_u32(arity)),false,false,true),h.property(text.code_units("name"),v.Value.Text(name),false,false,true)];
    return h.Allocated{objects:h.replace(allocated.objects,allocated.id,h.Object{..object,properties:properties}),id:allocated.id};
}
fn method(objects:List<h.Object>,owner:u64,item:Method)->List<h.Object> {
    let allocated=function(objects,text.code_units(item.name),item.arity,item.code);
    return h.define(allocated.objects,owner,h.property(text.code_units(item.name),v.Value.Object(allocated.id),true,false,true)).objects;
}
fn methods(objects:List<h.Object>,owner:u64,items:List<Method>)->List<h.Object> {
    return foldl(items,objects,fn(item)=>fn(objects)=>method(objects,owner,item));
}
fn alias(objects:List<h.Object>,owner:u64,key:h.Key,name:String)->List<h.Object> {
    let value=h.get(objects,owner,text.code_units(name)).fold(fn(value)=>value,fn(error)=>v.Value.Undefined);
    return h.define(objects,owner,h.data(key,value,true,false,true)).objects;
}
fn tag(objects:List<h.Object>,owner:u64,name:String)->List<h.Object> {
    return h.define(objects,owner,h.data(h.Key.Symbol(1),v.Value.Text(text.code_units(name)),false,false,true)).objects;
}
fn pending(objects:List<h.Object>,owner:u64,names:List<String>)->List<h.Object> {
    return foldl(names,objects,fn(name)=>fn(objects)=>h.define(objects,owner,h.Property{..h.property(text.code_units(name),v.Value.Undefined,true,false,true),reserved:true}).objects);
}
fn constructor(objects:List<h.Object>,id:u64,prototype:u64)->List<h.Object> {
    let objects=h.define(objects,id,h.property(text.code_units("prototype"),v.Value.Object(prototype),false,false,false)).objects;
    let objects=h.define(objects,prototype,h.property(text.code_units("constructor"),v.Value.Object(id),true,false,true)).objects;
    let getter=function(objects,text.code_units("get [Symbol.species]"),0,4294967201);
    return h.define(getter.objects,id,h.Property{..h.accessor(h.Key.Symbol(11),v.Value.Object(getter.id),v.Value.Undefined),enumerable:false}).objects;
}
fn size(objects:List<h.Object>,prototype:u64,code:u32)->List<h.Object> {
    let getter=function(objects,text.code_units("get size"),0,code);
    return h.define(getter.objects,prototype,h.Property{..h.accessor(h.Key.Text(text.code_units("size")),v.Value.Object(getter.id),v.Value.Undefined),enumerable:false}).objects;
}
fn realm(objects:List<h.Object>,iterator:u64)->Realm {
    let map=function(objects,text.code_units("Map"),0,4294967223);
    let set=function(map.objects,text.code_units("Set"),0,4294967222);
    let mp=h.literal(set.objects);
    let sp=h.literal(mp.objects);
    let mi=h.allocate(sp.objects,h.Object{..h.empty(),prototype:Some(iterator)});
    let si=h.allocate(mi.objects,h.Object{..h.empty(),prototype:Some(iterator)});
    let objects=constructor(si.objects,map.id,mp.id);
    let objects=constructor(objects,set.id,sp.id);
    let objects=methods(objects,mp.id,[Method{name:"get",arity:1,code:4294967220},Method{name:"set",arity:2,code:4294967221},Method{name:"has",arity:1,code:4294967219},Method{name:"delete",arity:1,code:4294967218},Method{name:"clear",arity:0,code:4294967217},Method{name:"entries",arity:0,code:4294967213},Method{name:"forEach",arity:1,code:4294967212},Method{name:"keys",arity:0,code:4294967215}]);
    let objects=size(objects,mp.id,4294967216);
    let objects=methods(objects,mp.id,[Method{name:"values",arity:0,code:4294967214}]);
    let objects=methods(objects,mp.id,[Method{name:"getOrInsert",arity:2,code:4294967199},Method{name:"getOrInsertComputed",arity:2,code:4294967198}]);
    let objects=tag(alias(objects,mp.id,h.Key.Symbol(3),"entries"),mp.id,"Map");
    let objects=methods(objects,sp.id,[Method{name:"has",arity:1,code:4294967210},Method{name:"add",arity:1,code:4294967211},Method{name:"delete",arity:1,code:4294967209}]);
    let objects=methods(objects,sp.id,[Method{name:"difference",arity:1,code:4294967193}]);
    let objects=methods(objects,sp.id,[Method{name:"clear",arity:0,code:4294967208},Method{name:"entries",arity:0,code:4294967205},Method{name:"forEach",arity:1,code:4294967204}]);
    let objects=methods(objects,sp.id,[Method{name:"intersection",arity:1,code:4294967194},Method{name:"isSubsetOf",arity:1,code:4294967191},Method{name:"isSupersetOf",arity:1,code:4294967190},Method{name:"isDisjointFrom",arity:1,code:4294967189}]);
    let objects=size(objects,sp.id,4294967207);
    let objects=methods(objects,sp.id,[Method{name:"symmetricDifference",arity:1,code:4294967192},Method{name:"union",arity:1,code:4294967195}]);
    let objects=methods(objects,sp.id,[Method{name:"values",arity:0,code:4294967206}]);
    let objects=alias(objects,sp.id,h.Key.Text(text.code_units("keys")),"values");
    let objects=tag(alias(objects,sp.id,h.Key.Symbol(3),"values"),sp.id,"Set");
    let objects=tag(methods(objects,mi.id,[Method{name:"next",arity:0,code:4294967203}]),mi.id,"Map Iterator");
    let objects=tag(methods(objects,si.id,[Method{name:"next",arity:0,code:4294967202}]),si.id,"Set Iterator");
    let objects=methods(objects,map.id,[Method{name:"groupBy",arity:2,code:4294967197}]);
    return Realm{objects:objects,intrinsics:Intrinsics{map:map.id,set:set.id,map_prototype:mp.id,set_prototype:sp.id,map_iterator:mi.id,set_iterator:si.id}};
}
fn slots(objects:List<h.Object>,receiver:v.Value,set:Bool)->Result<keyed.Slots,c.Failure> {
    return h.identity(receiver).fold(fn(id)=>h.object(objects,id).fold(fn(object)=>object.collection.fold(fn(slots)=>if slots.set==set {Ok(slots)} else {Err(c.Failure.Type)},fn(unit)=>Err(c.Failure.Type)),fn(error)=>Err(error)),fn(unit)=>Err(c.Failure.Type));
}
fn update(objects:List<h.Object>,receiver:v.Value,data:keyed.Data)->Result<List<h.Object>,c.Failure> {
    return h.identity(receiver).fold(fn(id)=>h.object(objects,id).fold(fn(object)=>object.collection.fold(fn(slots)=>Ok(h.replace(objects,id,h.Object{..object,collection:Some(keyed.Slots{..slots,data:data})})),fn(unit)=>Err(c.Failure.Type)),fn(error)=>Err(error)),fn(unit)=>Err(c.Failure.Type));
}
fn iterator(objects:List<h.Object>,receiver:v.Value,set:Bool)->Result<keyed.Iterator,c.Failure> {
    return h.identity(receiver).fold(fn(id)=>h.object(objects,id).fold(fn(object)=>object.collection_iterator.fold(fn(cursor)=>if cursor.set==set {Ok(cursor)} else {Err(c.Failure.Type)},fn(unit)=>Err(c.Failure.Type)),fn(error)=>Err(error)),fn(unit)=>Err(c.Failure.Type));
}
fn iterator_update(objects:List<h.Object>,receiver:v.Value,cursor:keyed.Iterator)->Result<List<h.Object>,c.Failure> {
    return h.identity(receiver).fold(fn(id)=>h.object(objects,id).fold(fn(object)=>Ok(h.replace(objects,id,h.Object{..object,collection_iterator:Some(cursor)})),fn(error)=>Err(error)),fn(unit)=>Err(c.Failure.Type));
}

record Grouped { objects:List<h.Object>, data:keyed.Data, }
fn grouped(objects:List<h.Object>,data:keyed.Data,group:grouping.Group)->Result<Grouped,c.Failure> {
    let array=object_ops.value_array(objects,group.values);
    return keyed.set(data,group.key,v.Value.Object(array.id)).fold(fn(data)=>Ok(Grouped{objects:array.objects,data:data}),fn(error)=>Err(error));
}
fn grouped_map(objects:List<h.Object>,groups:grouping.Data,prototype:u64)->Result<h.Allocated,c.Failure> {
    let initial:Result<Grouped,c.Failure>=Ok(Grouped{objects:objects,data:keyed.empty()});
    let complete=foldl(groups.groups,initial,fn(group)=>fn(result)=>result.fold(fn(current)=>grouped(current.objects,current.data,group),fn(error)=>Err(error)));
    return complete.fold(fn(current)=>Ok(h.allocate(current.objects,h.Object{..h.empty(),prototype:Some(prototype),collection:Some(keyed.Slots{set:false,data:current.data})})),fn(error)=>Err(error));
}
