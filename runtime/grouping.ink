module Ink.Web.Grouping;
import "value.ink" as v;
import "equality.ink" as equality;
import "keyed-collection.ink" as keyed;
import "completion.ink" as c;

// GroupBy accumulates ordinary values before allocating result arrays. No
// source getter, constructor, Map.set or Array.push is involved in this data.
record Group { key:v.Value, values:List<v.Value>, }
record Data { groups:List<Group>, }
record Search { index:u32, found:Option<u32>, }
fn empty()->Data {return Data{groups:[]};}
fn missing()->Group {return Group{key:v.Value.Undefined,values:[]};}
fn step(data:Data,key:v.Value,state:Search)->Search {
    return Search{index:state.index+1,found:if equality.same_value_zero(data.groups.at_or(state.index,missing()).key,key) {Some(state.index)} else {None}};
}
fn find(data:Data,key:v.Value)->Option<u32> {
    return repeat_until(length(data.groups),Search{index:0,found:None},fn(state)=>state.found.fold(fn(index)=>true,fn(unit)=>false),fn(index)=>fn(state)=>step(data,key,state)).found;
}
fn append_existing(data:Data,index:u32,value:v.Value)->Result<Data,c.Failure> {
    let group=data.groups.at_or(index,missing());
    return if keyed.can_append(length(group.values)) {
        Ok(Data{groups:buffer(data.groups).set(index,Group{..group,values:group.values.concat([value])}).freeze()})
    } else {Err(c.Failure.Capability)};
}
fn append_new(data:Data,key:v.Value,value:v.Value)->Result<Data,c.Failure> {
    return if keyed.can_append(length(data.groups)) {
        Ok(Data{groups:data.groups.concat([Group{key:keyed.canonical_key(key),values:[value]}])})
    } else {Err(c.Failure.Capability)};
}
fn append(data:Data,key:v.Value,value:v.Value)->Result<Data,c.Failure> {
    return find(data,key).fold(fn(index)=>append_existing(data,index,value),fn(unit)=>append_new(data,key,value));
}
fn can_step(index:f64)->Bool {return index<9007199254740991f64;}
