module Ink.Web.CallList;
import "value.ink" as v;

// CreateListFromArrayLike retains the full ToLength domain. Collection is
// resumable, visits holes through ordinary Get, and never uses an iterator.
// receiver holds thisArgument for calls and newTarget for construction.
record State { callee:v.Value, receiver:v.Value, source:v.Value, values:List<v.Value>, size:f64, cursor:f64, construct:Bool, }
fn start(callee:v.Value,receiver:v.Value,source:v.Value,construct:Bool)->State {
    return State{callee:callee,receiver:receiver,source:source,values:[],size:0f64,cursor:0f64,construct:construct};
}
fn append(state:State,value:v.Value)->State {
    return State{..state,values:state.values.concat([value]),cursor:state.cursor+1f64};
}
