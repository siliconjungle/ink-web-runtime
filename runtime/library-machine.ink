module Ink.Web.LibraryMachine;
import "machine.ink" as m;
import "value.ink" as v;
import "completion.ink" as c;
import "heap.ink" as h;
import "environment.ink" as e;
import "symbol.ink" as symbols;
import "work.ink" as w;

// Protocol v1 composes ordinary Ink library handlers with the v15 JS machine.
// Old machine layouts/programs/checkpoints are not migrated. No backend or
// source-library name is recognized. Handlers/DOM stores live in the caller's
// ordinary Ink world, not behind an opaque host implementation.
record Binding { object:u64, key:u32, }
record Outcome { throwing:Bool, value:v.Value, }
record Request { call:Int, ticket:Int, key:u32, function:u64, receiver:v.Value, arguments:List<v.Value>, callback:Option<Outcome>, }
record Control {
    pc:u32, environment:u32, stack:List<v.Value>, references:List<w.Reference>,
    frames:List<m.Frame>, handlers:List<m.Handler>, jobs:List<w.Job>,
    status:m.Status, result:v.Value, failure:Option<c.Failure>, this_id:u32, new_target:v.Value,
}
record Callback { control:Control, request:Request, }
record State { schema:u32, machine:m.State, allowed:List<u32>, bindings:List<Binding>, waiting:Option<Request>, callbacks:List<Callback>, sequence:Int, work:Int, }
record Allocated { state:State, value:v.Value, }
record Observation { schema:u32, phase:u32, machine:m.Observation, waiting:Option<Request>, work:Int, }
record Globals { index:u32, keys:List<u32>, valid:Bool, }
record Intercept { found:Bool, call:m.Call, binding:Binding, }

fn sentinel()->u32 {return 4294967177;}
fn missing_request()->Request {return Request{call:0,ticket:0,key:0,function:0,receiver:v.Value.Undefined,arguments:[],callback:None};}
fn contains(keys:List<u32>,key:u32)->Bool {return foldl(keys,false,fn(item)=>fn(found)=>found || item==key);}
fn global_step(program:m.Program,state:Globals,key:u32)->Globals {
    return Globals{index:state.index+1,keys:state.keys.concat([key]),valid:state.valid && key>=10 && key<length(program.names) && !contains(state.keys,key)};
}
fn start(program:m.Program,web_strict:Bool,allowed:List<u32>)->State {
    let machine=if web_strict {m.start_web_strict(program)} else {m.start(program)};
    let globals=foldl(allowed,Globals{index:0,keys:[],valid:true},fn(key)=>fn(state)=>global_step(program,state,key));
    return State{schema:1,machine:if program.version==15 && globals.valid {machine} else {m.fault(machine,c.Failure.InvalidState)},allowed:allowed,bindings:[],waiting:None,callbacks:[],sequence:0,work:0};
}
fn valid_value(state:State,value:v.Value)->Bool {
    return match value {
        v.Value.Object(id)=>id<word_widen_u32_to_u64(length(state.machine.objects)),
        v.Value.Symbol(id)=>symbols.valid(state.machine.symbols,id),
        v.Value.Text(units)=>foldl(units,true,fn(unit)=>fn(valid)=>valid && unit<=65535),
        v.Value.Undefined=>true,v.Value.Null=>true,v.Value.Boolean(value)=>true,
        v.Value.Number(value)=>true,v.Value.BigInteger(value)=>true,
    };
}
fn register(state:State,key:u32,name:List<u32>,arity:u32)->Result<Allocated,c.Failure> {
    if state.schema!=1 || state.machine.status==m.Status.Fault || !foldl(name,true,fn(unit)=>fn(valid)=>valid && unit<=65535) {return Err(c.Failure.InvalidState);}
    let allocated=h.function(state.machine.objects,sentinel(),0,name,arity,false,false,0,v.Value.Undefined);
    return Ok(Allocated{state:State{..state,machine:m.State{..state.machine,objects:allocated.objects},bindings:state.bindings.concat([Binding{object:allocated.id,key:key}])},value:v.Value.Object(allocated.id)});
}
fn expose(state:State,key:u32,value:v.Value)->Result<State,c.Failure> {
    if state.schema!=1 || state.machine.status!=m.Status.Running || state.machine.steps!=0 || state.waiting!=None || length(state.callbacks)!=0 ||
        !contains(state.allowed,key) || !valid_value(state,value) {return Err(c.Failure.InvalidState);}
    let root=state.machine.environments.at_or(0,e.empty());
    if e.local(root.bindings,key)!=None {return Err(c.Failure.InvalidState);}
    let declared=e.declare(state.machine.environments,0,key,true,true,value);
    return declared.failure.fold(fn(error)=>Err(error),fn(unit)=>Ok(State{..state,machine:m.State{..state.machine,environments:declared.environments}}));
}
fn lookup(state:State,callee:v.Value)->Option<Binding> {
    return h.identity(callee).fold(fn(id)=>foldl(state.bindings,None,fn(binding)=>fn(found)=>if binding.object==id {Some(binding)} else {found}),fn(unit)=>None);
}
fn interception(state:State)->Intercept {
    let pending=m.pending_call(state.machine);
    let call=pending.fold(fn(call)=>call,fn(unit)=>m.Call{callee:v.Value.Undefined,receiver:v.Value.Undefined,arguments:[]});
    let binding=lookup(state,call.callee);
    return Intercept{found:pending!=None && binding!=None,call:call,binding:binding.fold(fn(binding)=>binding,fn(unit)=>Binding{object:0,key:0})};
}
fn suspend(state:State,call:m.Call,binding:Binding)->State {
    let ticket=state.sequence+1;
    return m.consume_call(state.machine).fold(fn(machine)=>State{..state,machine:machine,waiting:Some(Request{call:ticket,ticket:ticket,key:binding.key,function:binding.object,
        receiver:call.receiver,arguments:call.arguments,callback:None}),sequence:ticket,work:state.work+1},fn(error)=>State{..state,machine:m.fault(state.machine,error)});
}
fn save(machine:m.State)->Control {
    return Control{pc:machine.pc,environment:machine.environment,stack:machine.stack,references:machine.references,frames:machine.frames,
        handlers:machine.handlers,jobs:machine.jobs,status:machine.status,result:machine.result,failure:machine.failure,this_id:machine.this_id,new_target:machine.new_target};
}
fn restore(machine:m.State,control:Control)->m.State {
    // Keep every mutable store and monotone step count produced by JS callbacks:
    // heap, environments, this cells, symbols and weak storage are not rolled back.
    return m.State{..machine,pc:control.pc,environment:control.environment,stack:control.stack,references:control.references,frames:control.frames,
        handlers:control.handlers,jobs:control.jobs,status:control.status,result:control.result,failure:control.failure,this_id:control.this_id,new_target:control.new_target};
}
fn callback_finished(state:State)->State {
    let last=length(state.callbacks)-1;
    let frame=state.callbacks.at_or(last,Callback{control:save(state.machine),request:missing_request()});
    let ticket=state.sequence+1;
    return State{..state,machine:restore(state.machine,frame.control),callbacks:state.callbacks.take(last),sequence:ticket,work:state.work+1,
        waiting:Some(Request{..frame.request,ticket:ticket,callback:Some(Outcome{throwing:state.machine.status==m.Status.Thrown,value:state.machine.result})})};
}
fn step(program:m.Program,state:State)->State {
    if state.schema!=1 || program.version!=15 {return State{..state,machine:m.fault(state.machine,c.Failure.InvalidState)};}
    if state.waiting!=None {return state;}
    if state.machine.status==m.Status.Fault {return state;}
    if state.machine.status!=m.Status.Running {return if length(state.callbacks)>0 {callback_finished(state)} else {state};}
    let next=interception(state);
    if next.found {return suspend(state,next.call,next.binding);}
    return State{..state,machine:m.step(program,state.machine),work:state.work+1};
}
fn terminal(state:State)->Bool {
    return state.waiting!=None || state.machine.status==m.Status.Fault || state.machine.status!=m.Status.Running && length(state.callbacks)==0;
}
fn advance(program:m.Program,state:State,budget:u32)->State {
    if state.schema!=1 || program.version!=15 {return State{..state,machine:m.fault(state.machine,c.Failure.InvalidState)};}
    return repeat_until(budget,state,fn(state)=>terminal(state),fn(index)=>fn(state)=>step(program,state));
}
fn ticket(state:State,id:Int)->Bool {
    return state.schema==1 && state.machine.status==m.Status.Running && state.waiting.fold(fn(request)=>request.ticket==id,fn(unit)=>false);
}
fn reply(state:State,id:Int,value:v.Value,throwing:Bool)->Result<State,c.Failure> {
    if !ticket(state,id) || !valid_value(state,value) {return Err(c.Failure.InvalidState);}
    let machine=if throwing {m.throw_value(state.machine,value)} else {m.push(state.machine,value)};
    return Ok(State{..state,machine:machine,waiting:None,work:state.work+1});
}
fn fail(state:State,id:Int,error:c.Failure)->Result<State,c.Failure> {
    return if !ticket(state,id) {Err(c.Failure.InvalidState)} else {Ok(State{..state,machine:m.failure(state.machine,error),waiting:None,work:state.work+1})};
}
fn callback(program:m.Program,state:State,id:Int,callee:v.Value,receiver:v.Value,arguments:List<v.Value>)->Result<State,c.Failure> {
    if program.version!=15 || !ticket(state,id) || !valid_value(state,callee) || !valid_value(state,receiver) ||
        !foldl(arguments,true,fn(value)=>fn(valid)=>valid && valid_value(state,value)) {return Err(c.Failure.InvalidState);}
    return state.waiting.fold(fn(request)=>Ok(callback_start(program,state,request,callee,receiver,arguments)),fn(unit)=>Err(c.Failure.InvalidState));
}
fn callback_start(program:m.Program,state:State,request:Request,callee:v.Value,receiver:v.Value,arguments:List<v.Value>)->State {
    let machine=m.State{..state.machine,status:m.Status.Running,failure:None,pc:4294967295,stack:[],references:[],frames:[],handlers:[],result:v.Value.Undefined,this_id:0,
        jobs:[w.job(24,v.Value.Undefined,v.Value.Undefined,0,0)],new_target:v.Value.Undefined};
    return State{..state,machine:m.call_value(program,machine,callee,receiver,arguments),waiting:None,
        callbacks:state.callbacks.concat([Callback{control:save(state.machine),request:request}]),work:state.work+1};
}
fn invoke(program:m.Program,state:State,key:u32,arguments:List<v.Value>)->State {
    return if state.schema!=1 || program.version!=15 || state.waiting!=None || length(state.callbacks)>0 {State{..state,machine:m.fault(state.machine,c.Failure.InvalidState)}} else {
        State{..state,machine:m.invoke(program,state.machine,key,arguments)}
    };
}
fn observe(state:State)->Observation {
    let phase:u32=if state.schema!=1 || state.machine.status==m.Status.Fault {4} else {if state.waiting!=None {1} else {
        if state.machine.status==m.Status.Running || length(state.callbacks)>0 {0} else {if state.machine.status==m.Status.Thrown {3} else {2}}
    }};
    return Observation{schema:state.schema,phase:phase,machine:m.observe(state.machine),waiting:state.waiting,work:state.work};
}
