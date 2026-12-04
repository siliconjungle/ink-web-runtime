module Ink.Web.LibraryArguments;
import "library-machine.ink" as library;
import "library-conversion.ink" as conversion;
import "machine.ink" as m;
import "value.ink" as v;
import "completion.ink" as c;

// Resumable, left-to-right argument conversion for ordinary libraries.
// Types:0 DOMString,1 nullable DOMString,2 boolean,3 optional boolean.
// Optional undefined remains Undefined (missing); it is not Boolean(false).
// Stable call identity distinguishes nested calls while tickets change.
record Job { call:Int, types:List<u32>, cursor:u32, values:List<v.Value>, awaiting:Bool, }
record State { schema:u32, jobs:List<Job>, }
record Step { state:State, library:library.State, values:List<v.Value>, ready:Bool, throwing:Bool, value:v.Value, }
record Progress { state:State, library:library.State, request:library.Request, job:Job, ready:Bool, waiting:Bool, }
fn empty()->State {return State{schema:1,jobs:[]};}
fn missing()->Job {return Job{call:0,types:[],cursor:0,values:[],awaiting:false};}
fn lookup(state:State,call:Int)->Option<Job> {return foldl(state.jobs,None,fn(job)=>fn(found)=>if job.call==call {Some(job)} else {found});}
fn remove(state:State,call:Int)->State {return State{..state,jobs:foldl(state.jobs,[],fn(job)=>fn(jobs)=>if job.call==call {jobs} else {jobs.concat([job])})};}
fn save(state:State,job:Job)->State {return State{..state,jobs:remove(state,job.call).jobs.concat([job])};}
fn fault(state:State,input:library.State)->Step {return Step{state:state,library:library.State{..input,waiting:None,machine:m.fault(input.machine,c.Failure.InvalidState)},values:[],ready:false,throwing:false,value:v.Value.Undefined};}
fn consumed(job:Job,value:v.Value)->Job {return Job{..job,cursor:job.cursor+1,values:job.values.concat([value]),awaiting:false};}
fn advance(program:m.Program,progress:Progress)->Progress {
    let job=progress.job;let request=progress.request;let input=progress.library;
    if job.cursor==length(job.types) {return Progress{..progress,ready:true};}
    let kind=job.types.at_or(job.cursor,4294967295);
    let value=request.arguments.at_or(job.cursor,v.Value.Undefined);
    if kind==1 && (value==v.Value.Null || value==v.Value.Undefined) {return Progress{..progress,job:consumed(job,v.Value.Null)};}
    if kind==2 || kind==3 {return Progress{..progress,job:consumed(job,if kind==3 && value==v.Value.Undefined {v.Value.Undefined} else {v.Value.Boolean(v.truthy(value))})};}
    if kind>1 {return Progress{..progress,library:fault(progress.state,input).library,waiting:true};}
    let next=save(progress.state,Job{..job,awaiting:true});
    return conversion.string(program,input,request.ticket,value).fold(fn(input)=>Progress{..progress,state:next,library:input,waiting:true},fn(error)=>Progress{..progress,state:next,library:fault(next,input).library,waiting:true});
}
fn drive(program:m.Program,state:State,input:library.State,request:library.Request,job:Job)->Step {
    let next=repeat_until(length(job.types)+1,Progress{state:state,library:input,request:request,job:job,ready:false,waiting:false},fn(progress)=>progress.ready || progress.waiting,
        fn(index)=>fn(progress)=>advance(program,progress));
    return Step{state:if next.ready {remove(next.state,job.call)} else {next.state},library:next.library,values:if next.ready {next.job.values} else {[]},ready:next.ready,throwing:false,value:v.Value.Undefined};
}
fn resume(program:m.Program,state:State,input:library.State,request:library.Request,job:Job)->Step {
    if !job.awaiting {return fault(state,input);}
    return request.callback.fold(fn(outcome)=>if outcome.throwing {
        Step{state:remove(state,job.call),library:input,values:[],ready:true,throwing:true,value:outcome.value}
    } else {if v.kind(outcome.value)!=5 {fault(state,input)} else {drive(program,state,input,request,consumed(job,outcome.value))}},fn(unit)=>fault(state,input));
}
fn convert(program:m.Program,state:State,input:library.State,request:library.Request,types:List<u32>)->Step {
    if state.schema!=1 || !library.ticket(input,request.ticket) {return fault(state,input);}
    let existing=lookup(state,request.call);
    return existing.fold(fn(job)=>if job.types==types {resume(program,state,input,request,job)} else {fault(state,input)},fn(unit)=>if request.callback!=None {fault(state,input)} else {
        drive(program,state,input,request,Job{call:request.call,types:types,cursor:0,values:[],awaiting:false})
    });
}
