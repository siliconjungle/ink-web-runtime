module Ink.Web.SetOperation;
import "value.ink" as v;
import "keyed-collection.ink" as keyed;
import "completion.ink" as c;

// GetSetRecord and iterator/callback effects are performed by the VM. This
// library holds the ordinary data carried across those resumable effects.
// Modes: union, intersection, difference, symmetricDifference, isSubsetOf,
// isSupersetOf, isDisjointFrom. Result copies retain tombstone positions.
record State { mode:u32, receiver:v.Value, other:v.Value, size:f64,
    has:v.Value, keys:v.Value, iterator:v.Value, next:v.Value,
    data:keyed.Data, index:u32, candidate:v.Value, }
fn empty(mode:u32,receiver:v.Value,other:v.Value)->State {
    return State{mode:mode,receiver:receiver,other:other,size:0f64,
        has:v.Value.Undefined,keys:v.Value.Undefined,iterator:v.Value.Undefined,next:v.Value.Undefined,
        data:keyed.empty(),index:0,candidate:v.Value.Undefined};
}
fn query(mode:u32)->Bool {return mode>=4;}
fn early(state:State,data:keyed.Data)->Option<Bool> {
    let size=f64_from_u32(keyed.size(data));
    return if state.mode==4 && size>state.size || state.mode==5 && size<state.size {Some(false)} else {None};
}
fn uses_has(state:State,data:keyed.Data)->Bool {
    return state.mode==4 || (state.mode==1 || state.mode==2 || state.mode==6) && f64_from_u32(keyed.size(data))<=state.size;
}
fn copy_before_iterator(mode:u32)->Bool {return mode==2;}
fn copy_after_iterator(mode:u32)->Bool {return mode==0 || mode==3;}
fn has_source(state:State,current:keyed.Data)->keyed.Data {return if state.mode==2 {state.data} else {current};}
fn has_short_circuit(mode:u32,present:Bool)->Bool {return mode==4 && !present || mode==6 && present;}
fn key_short_circuit(mode:u32,present:Bool)->Bool {return mode==5 && !present || mode==6 && present;}
fn append(state:State,key:v.Value)->Result<State,c.Failure> {
    return keyed.set(state.data,key,keyed.canonical_key(key)).fold(fn(data)=>Ok(State{..state,data:data}),fn(error)=>Err(error));
}
fn after_has(state:State,present:Bool)->Result<State,c.Failure> {
    if state.mode==1 && present {return append(state,state.candidate);}
    return Ok(if state.mode==2 && present {State{..state,data:keyed.remove(state.data,state.candidate).data}} else {state});
}
fn after_key(state:State,current:keyed.Data,key:v.Value)->Result<State,c.Failure> {
    let present=keyed.has(current,key);
    if state.mode==0 || state.mode==1 && present || state.mode==3 && !present {return append(state,key);}
    return Ok(if state.mode==2 || state.mode==3 && present {State{..state,data:keyed.remove(state.data,key).data}} else {state});
}
