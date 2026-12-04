module Ink.Web.LibraryModules;
import "modules.ink" as modules;
import "library-machine.ink" as library;
import "machine.ink" as m;
import "value.ink" as v;
import "completion.ink" as c;

// Project protocol schema1 owns one machine/heap, inside library.State. Module
// controller metadata stays outside JS callback control: a callback cannot
// advance module instantiation, namespace population or dependency evaluation.
// Existing Modules.State and all saved machine/project packets are unchanged.
record State { schema:u32, library:library.State, phase:u32, cursor:u32, item:u32, work:Int, }
record Allocated { state:State, value:v.Value, }

fn controller(state:State)->modules.State {
    return modules.State{machine:state.library.machine,phase:state.phase,cursor:state.cursor,item:state.item,work:state.work};
}
fn updated(state:State,next:modules.State)->State {
    return State{..state,library:library.State{..state.library,machine:next.machine},phase:next.phase,cursor:next.cursor,item:next.item,work:next.work};
}
fn invalid(state:State)->State {
    return State{..state,phase:4,library:library.State{..state.library,machine:m.fault(state.library.machine,c.Failure.InvalidState)}};
}
fn start(project:modules.Project,web_strict:Bool,allowed:List<u32>)->State {
    let initial=library.start(project.program,web_strict,allowed);
    let state=State{schema:1,library:initial,phase:0,cursor:0,item:0,work:0};
    if initial.machine.status==m.Status.Fault {return State{..state,phase:4};}
    return updated(state,modules.start_machine(project,initial.machine));
}
fn terminal(state:State)->Bool {
    return state.schema!=1 || state.library.schema!=1 || state.phase==4 || state.library.waiting!=None ||
        state.library.machine.status==m.Status.Fault ||
        (length(state.library.callbacks)==0 && modules.terminal(controller(state)));
}
fn step(project:modules.Project,state:State)->State {
    if state.schema!=1 || state.library.schema!=1 || project.program.version!=15 {return invalid(state);}
    if terminal(state) {return state;}
    // Callbacks, including Done/Thrown callback outcomes, must run to the
    // library return boundary before the project controller sees completion.
    if length(state.library.callbacks)>0 {
        return State{..state,library:library.step(project.program,state.library),work:state.work+1};
    }
    if (state.phase==0 || state.phase==2 || state.phase==3) && state.library.machine.status==m.Status.Running {
        return State{..state,library:library.step(project.program,state.library),work:state.work+1};
    }
    // This path only performs controller transitions/namespace/import work.
    // Running JS instructions above always pass through the generic boundary.
    return updated(state,modules.step(project,controller(state)));
}
fn advance(project:modules.Project,state:State,budget:u32)->State {
    if state.schema!=1 || state.library.schema!=1 || project.program.version!=15 {return invalid(state);}
    return repeat_until(budget,state,fn(state)=>terminal(state),fn(index)=>fn(state)=>step(project,state));
}
fn register(state:State,key:u32,name:List<u32>,arity:u32)->Result<Allocated,c.Failure> {
    if state.schema!=1 {return Err(c.Failure.InvalidState);}
    return library.register(state.library,key,name,arity).fold(fn(allocated)=>
        Ok(Allocated{state:State{..state,library:allocated.state},value:allocated.value}),fn(error)=>Err(error));
}
fn expose(state:State,key:u32,value:v.Value)->Result<State,c.Failure> {
    if state.schema!=1 || state.work!=0 || state.phase!=0 {return Err(c.Failure.InvalidState);}
    return library.expose(state.library,key,value).fold(fn(next)=>Ok(State{..state,library:next}),fn(error)=>Err(error));
}
fn reply(state:State,ticket:Int,value:v.Value,throwing:Bool)->Result<State,c.Failure> {
    if state.schema!=1 {return Err(c.Failure.InvalidState);}
    return library.reply(state.library,ticket,value,throwing).fold(fn(next)=>Ok(State{..state,library:next}),fn(error)=>Err(error));
}
fn fail(state:State,ticket:Int,error:c.Failure)->Result<State,c.Failure> {
    if state.schema!=1 {return Err(c.Failure.InvalidState);}
    return library.fail(state.library,ticket,error).fold(fn(next)=>Ok(State{..state,library:next}),fn(error)=>Err(error));
}
fn callback(project:modules.Project,state:State,ticket:Int,callee:v.Value,receiver:v.Value,arguments:List<v.Value>)->Result<State,c.Failure> {
    if state.schema!=1 {return Err(c.Failure.InvalidState);}
    return library.callback(project.program,state.library,ticket,callee,receiver,arguments).fold(fn(next)=>Ok(State{..state,library:next}),fn(error)=>Err(error));
}
fn idle(state:State)->Bool {
    return state.schema==1 && state.library.schema==1 && state.library.waiting==None && length(state.library.callbacks)==0;
}
fn invoke(project:modules.Project,state:State,key:u32,arguments:List<v.Value>)->State {
    if project.program.version!=15 || !idle(state) {return invalid(state);}
    return updated(state,modules.invoke(project,controller(state),key,arguments));
}
fn read_export(project:modules.Project,state:State,key:u32)->State {
    if project.program.version!=15 || !idle(state) {return invalid(state);}
    return updated(state,modules.read_export(project,controller(state),key));
}
fn observe(state:State)->library.Observation {
    let observation=library.observe(state.library);
    if state.schema!=1 {return library.Observation{..observation,schema:state.schema,phase:4,machine:m.observe(m.fault(state.library.machine,c.Failure.InvalidState))};}
    // Done during instantiation/evaluation is an intermediate controller
    // state. Pending calls and callback outcomes retain the library phase.
    return library.Observation{..observation,machine:modules.observe(controller(state)),phase:
        if state.phase!=3 && state.phase!=4 && observation.phase==2 {0} else {observation.phase}};
}
