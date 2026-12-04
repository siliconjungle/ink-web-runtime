module Ink.Web.Aggregate;
import "heap.ink" as h;
import "descriptor.ink" as d;
import "value.ink" as v;

record Definition { key:h.Key, descriptor:d.Descriptor, }
// Modes: 0 DefineProperties, 1 values, 2 entries, 3 descriptors, 4 assign,
// 5 seal, 6 freeze, 7 isSealed, 8 isFrozen, 9 CopyDataProperties.
// Definition collection and application
// are separate phases; source getters may themselves mutate arbitrary state.
record State { mode:u32, target:v.Value, source:v.Value, keys:List<h.Key>, cursor:u32,
    sources:List<v.Value>, source_cursor:u32, definitions:List<Definition>, values:List<v.Value>, applying:Bool, excluded:List<h.Key>, }
fn empty(mode:u32,target:v.Value)->State {
    return State{mode:mode,target:target,source:v.Value.Undefined,keys:[],cursor:0,sources:[],source_cursor:0,definitions:[],values:[],applying:false,excluded:[]};
}
fn current(state:State)->h.Key {return state.keys.at_or(state.cursor,h.Key.Text([]));}
fn next(state:State)->State {return State{..state,cursor:state.cursor+1};}
fn collected(state:State,descriptor:d.Descriptor)->State {
    return State{..state,cursor:state.cursor+1,definitions:state.definitions.concat([Definition{key:current(state),descriptor:descriptor}])};
}
fn missing()->Definition {return Definition{key:h.Key.Text([]),descriptor:d.empty()};}
