module Ink.Web.LibraryConversion;
import "library-machine.ink" as library;
import "machine.ink" as m;
import "value.ink" as v;
import "completion.ink" as c;
import "work.ink" as w;

// Ordinary library bindings need ECMAScript coercion, including observable
// getters, Symbol.toPrimitive, toString/valueOf, nested library calls and
// exceptions. Run it as a callback computation in the existing schema1
// protocol. The pending request returns with a fresh ticket and Outcome.
// No library-specific conversion opcode or machine/state layout is added.
fn string(program:m.Program,state:library.State,ticket:Int,value:v.Value)->Result<library.State,c.Failure> {
    return convert(program,state,ticket,value,false);
}
fn number(program:m.Program,state:library.State,ticket:Int,value:v.Value)->Result<library.State,c.Failure> {
    return convert(program,state,ticket,value,true);
}
fn convert(program:m.Program,state:library.State,ticket:Int,value:v.Value,numeric:Bool)->Result<library.State,c.Failure> {
    if program.version!=15 || !library.ticket(state,ticket) || !library.valid_value(state,value) {return Err(c.Failure.InvalidState);}
    return state.waiting.fold(fn(request)=>Ok(start(program,state,request,value,numeric)),fn(unit)=>Err(c.Failure.InvalidState));
}
fn start(program:m.Program,state:library.State,request:library.Request,value:v.Value,numeric:Bool)->library.State {
    // Same completion/control boundary as an ordinary JS callback. Mutable
    // stores are those of state.machine and remain those produced by coercion.
    let machine=m.State{..state.machine,status:m.Status.Running,failure:None,pc:4294967295,stack:[],references:[],frames:[],handlers:[],result:v.Value.Undefined,this_id:0,
        jobs:[w.job(24,v.Value.Undefined,v.Value.Undefined,0,0)],new_target:v.Value.Undefined};
    let next=if numeric {m.unary(program,machine,2,value)} else {m.string_conversion(program,machine,value)};
    return library.State{..state,machine:next,waiting:None,
        callbacks:state.callbacks.concat([library.Callback{control:library.save(state.machine),request:request}]),work:state.work+1};
}
