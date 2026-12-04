module Ink.Web.KeyedCollection;
import "value.ink" as v;
import "equality.ink" as equality;
import "completion.ink" as c;

// Ordinary ordered storage for eventual Map/Set intrinsics. This library does
// not install JS constructors, methods, brands or iterable constructors yet.
// Empty/set/delete/clear preserve unique active SameValueZero keys. Tombstones
// retain positions for live iterators while dropping strong key/value edges.
record Entry { key:v.Value, value:v.Value, active:Bool, }
record Data { entries:List<Entry>, }
record Search { index:u32, found:Option<u32>, }
record Mutation { data:Data, deleted:Bool, }
record Cursor { index:u32, done:Bool, }
record Step { cursor:Cursor, found:Bool, key:v.Value, value:v.Value, }
record Slots { set:Bool, data:Data, }
record Iterator { set:Bool, source:Option<u64>, kind:u32, cursor:Cursor, }

fn tombstone()->Entry {return Entry{key:v.Value.Undefined,value:v.Value.Undefined,active:false};}
fn empty()->Data {return Data{entries:[]};}
fn canonical_key(key:v.Value)->v.Value {
    return match key {
        v.Value.Number(n)=>v.Value.Number(if n==0f64 {0f64} else {n}),
        v.Value.Undefined=>key,v.Value.Null=>key,v.Value.Boolean(b)=>key,v.Value.BigInteger(n)=>key,
        v.Value.Text(s)=>key,v.Value.Symbol(id)=>key,v.Value.Object(id)=>key,
    };
}
fn search_step(data:Data,key:v.Value,state:Search)->Search {
    let item=data.entries.at_or(state.index,tombstone());
    return Search{index:state.index+1,found:if item.active && equality.same_value_zero(item.key,key) {Some(state.index)} else {None}};
}
fn find(data:Data,key:v.Value)->Option<u32> {
    return repeat_until(length(data.entries),Search{index:0,found:None},fn(state)=>state.found.fold(fn(index)=>true,fn(unit)=>false),
        fn(index)=>fn(state)=>search_step(data,key,state)).found;
}
fn has(data:Data,key:v.Value)->Bool {return find(data,key).fold(fn(index)=>true,fn(unit)=>false);}
fn get(data:Data,key:v.Value)->Option<v.Value> {
    return find(data,key).fold(fn(index)=>Some(data.entries.at_or(index,tombstone()).value),fn(unit)=>None);
}
fn size(data:Data)->u32 {return foldl(data.entries,0,fn(item)=>fn(count)=>if item.active {count+1} else {count});}
fn can_append(length:u32)->Bool {return length<4294967295;}
fn append(data:Data,key:v.Value,value:v.Value)->Result<Data,c.Failure> {
    return if can_append(length(data.entries)) {Ok(Data{entries:data.entries.concat([Entry{key:canonical_key(key),value:value,active:true}])})}
        else {Err(c.Failure.Capability)};
}
fn replace_value(data:Data,index:u32,value:v.Value)->Data {
    let item=data.entries.at_or(index,tombstone());
    return Data{entries:buffer(data.entries).set(index,Entry{..item,value:value}).freeze()};
}
fn set(data:Data,key:v.Value,value:v.Value)->Result<Data,c.Failure> {
    return find(data,key).fold(fn(index)=>Ok(replace_value(data,index,value)),fn(unit)=>append(data,key,value));
}
fn remove_at(data:Data,index:u32)->Mutation {
    return Mutation{data:Data{entries:buffer(data.entries).set(index,tombstone()).freeze()},deleted:true};
}
fn remove(data:Data,key:v.Value)->Mutation {
    return find(data,key).fold(fn(index)=>remove_at(data,index),fn(unit)=>Mutation{data:data,deleted:false});
}
fn clear(data:Data)->Data {return Data{entries:data.entries.map(fn(item)=>tombstone())};}
fn cursor()->Cursor {return Cursor{index:0,done:false};}
fn exhausted(cursor:Cursor)->Step {return Step{cursor:Cursor{..cursor,done:true},found:false,key:v.Value.Undefined,value:v.Value.Undefined};}
fn next_step(data:Data,state:Step)->Step {
    let item=data.entries.at_or(state.cursor.index,tombstone());
    return Step{cursor:Cursor{index:state.cursor.index+1,done:false},found:item.active,key:item.key,value:item.value};
}
fn next(data:Data,cursor:Cursor)->Step {
    if cursor.done || cursor.index>=length(data.entries) {return exhausted(cursor);}
    let found=repeat_until(length(data.entries)-cursor.index,Step{cursor:cursor,found:false,key:v.Value.Undefined,value:v.Value.Undefined},
        fn(step)=>step.found,fn(index)=>fn(step)=>next_step(data,step));
    return if found.found {found} else {exhausted(found.cursor)};
}
