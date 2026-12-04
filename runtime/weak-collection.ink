module Ink.Web.WeakCollection;
import "heap.ink" as h;
import "value.ink" as v;
import "completion.ink" as c;
import "symbol.ink" as symbols;
import "text.ink" as text;
import "keyed-collection.ink" as keyed;
import "collection.ink" as collections;

// Private identity-indexed weak slots remain distinct from strong heap slots.
// Future GC must treat entries as ephemerons, not ordinary strong roots.
// Eligibility/data/realm preparation alone does not supply that collector.
record Slots { id:u64, set:Bool, data:keyed.Data, }
record Store { entries:List<Slots>, }
record Search { index:u32, found:Option<u32>, }
record Intrinsics { map:u64, set:u64, map_prototype:u64, set_prototype:u64, }
record Realm { objects:List<h.Object>, intrinsics:Intrinsics, }
record Mutation { store:Store, deleted:Bool, }
fn empty()->Store {return Store{entries:[]};}
fn missing()->Slots {return Slots{id:0,set:false,data:keyed.empty()};}
fn eligible(store:symbols.Store,key:v.Value)->Bool {
    return match key {
        v.Value.Object(id)=>true,
        v.Value.Symbol(id)=>symbols.entry(store,id).fold(fn(entry)=>entry.registry==None,fn(error)=>false),
        v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(b)=>false,v.Value.Number(n)=>false,
        v.Value.BigInteger(n)=>false,v.Value.Text(s)=>false,
    };
}
fn search_step(store:Store,id:u64,state:Search)->Search {
    return Search{index:state.index+1,found:if store.entries.at_or(state.index,missing()).id==id {Some(state.index)} else {None}};
}
fn find(store:Store,id:u64)->Option<u32> {
    return repeat_until(length(store.entries),Search{index:0,found:None},fn(state)=>state.found!=None,
        fn(index)=>fn(state)=>search_step(store,id,state)).found;
}
fn slots(store:Store,receiver:v.Value,set:Bool)->Result<Slots,c.Failure> {
    return h.identity(receiver).fold(fn(id)=>find(store,id).fold(fn(index)=>
        if store.entries.at_or(index,missing()).set==set {Ok(store.entries.at_or(index,missing()))} else {Err(c.Failure.Type)},
        fn(unit)=>Err(c.Failure.Type)),fn(unit)=>Err(c.Failure.Type));
}
fn register(store:Store,id:u64,set:Bool)->Result<Store,c.Failure> {
    if find(store,id)!=None {return Err(c.Failure.InvalidState);}
    return if keyed.can_append(length(store.entries)) {Ok(Store{entries:store.entries.concat([Slots{id:id,set:set,data:keyed.empty()}])})} else {Err(c.Failure.Capability)};
}
fn update(store:Store,id:u64,data:keyed.Data)->Result<Store,c.Failure> {
    return find(store,id).fold(fn(index)=>Ok(Store{entries:buffer(store.entries).set(index,Slots{..store.entries.at_or(index,missing()),data:data}).freeze()}),fn(unit)=>Err(c.Failure.InvalidState));
}
fn insert(store:Store,slots:Slots,key:v.Value,value:v.Value,key_store:symbols.Store)->Result<Store,c.Failure> {
    if !eligible(key_store,key) {return Err(c.Failure.Type);}
    return keyed.set(slots.data,key,if slots.set {key} else {value}).fold(fn(data)=>update(store,slots.id,data),fn(error)=>Err(error));
}
fn remove(store:Store,slots:Slots,key:v.Value)->Result<Mutation,c.Failure> {
    let changed=keyed.remove(slots.data,key);
    return update(store,slots.id,changed.data).fold(fn(store)=>Ok(Mutation{store:store,deleted:changed.deleted}),fn(error)=>Err(error));
}
fn constructor(objects:List<h.Object>,id:u64,prototype:u64)->List<h.Object> {
    let objects=h.define(objects,id,h.property(text.code_units("prototype"),v.Value.Object(prototype),false,false,false)).objects;
    return h.define(objects,prototype,h.property(text.code_units("constructor"),v.Value.Object(id),true,false,true)).objects;
}
fn realm(objects:List<h.Object>)->Realm {
    let map=collections.function(objects,text.code_units("WeakMap"),0,4294967188);
    let set=collections.function(map.objects,text.code_units("WeakSet"),0,4294967187);
    let mp=h.literal(set.objects);let sp=h.literal(mp.objects);
    let objects=constructor(constructor(sp.objects,map.id,mp.id),set.id,sp.id);
    let objects=collections.methods(objects,mp.id,[
        collections.Method{name:"delete",arity:1,code:4294967186},collections.Method{name:"get",arity:1,code:4294967185},
        collections.Method{name:"set",arity:2,code:4294967184},collections.Method{name:"has",arity:1,code:4294967183},
        collections.Method{name:"getOrInsert",arity:2,code:4294967182},collections.Method{name:"getOrInsertComputed",arity:2,code:4294967181}]);
    let objects=collections.methods(objects,sp.id,[collections.Method{name:"delete",arity:1,code:4294967180},
        collections.Method{name:"has",arity:1,code:4294967179},collections.Method{name:"add",arity:1,code:4294967178}]);
    return Realm{objects:collections.tag(collections.tag(objects,mp.id,"WeakMap"),sp.id,"WeakSet"),
        intrinsics:Intrinsics{map:map.id,set:set.id,map_prototype:mp.id,set_prototype:sp.id}};
}
