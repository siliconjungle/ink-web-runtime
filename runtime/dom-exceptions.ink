module Ink.Web.DOMExceptions;
import "library-machine.ink" as library;
import "machine.ink" as m;
import "heap.ink" as heap;
import "value.ink" as v;
import "completion.ink" as c;
import "text.ink" as text;

// One-realm platform exception objects with private brands and WebIDL getters.
// Constructor exposure, complete legacy constants, serialization/stack and
// cross-realm integration remain separate requirements. No VM layout change.
record Entry { object:u64, name:List<u32>, message:List<u32>, code:u32, }
record State { schema:u32, owner:u32, prototype:u64, getters:List<u64>, entries:List<Entry>, }
record World { state:State, library:library.State, }
record Allocated { world:World, value:v.Value, }
fn empty(owner:u32)->State {return State{schema:1,owner:owner,prototype:0,getters:[],entries:[]};}
fn fault(world:World)->World {return World{..world,library:library.State{..world.library,waiting:None,machine:m.fault(world.library.machine,c.Failure.InvalidState)}};}
fn property(world:World,item:heap.Property)->World {
    let changed=heap.define(world.library.machine.objects,world.state.prototype,item);
    let next=World{..world,library:library.State{..world.library,machine:m.State{..world.library.machine,objects:changed.objects}}};
    return changed.failure.fold(fn(error)=>fault(next),fn(unit)=>next);
}
fn getter(world:World,name:String)->World {
    return library.register(world.library,world.state.owner,text.code_units("get ").concat(text.code_units(name)),0).fold(fn(allocated)=>
        property(World{state:State{..world.state,getters:world.state.getters.concat([heap.identity(allocated.value).fold(fn(id)=>id,fn(unit)=>0)])},library:allocated.state},heap.accessor(heap.Key.Text(text.code_units(name)),allocated.value,v.Value.Undefined)),fn(error)=>fault(world));
}
fn start(input:library.State,owner:u32)->World {
    let allocated=heap.allocate(input.machine.objects,heap.Object{..heap.empty(),prototype:Some(2)});
    let world=World{state:State{..empty(owner),prototype:allocated.id},library:library.State{..input,machine:m.State{..input.machine,objects:allocated.objects}}};
    let tagged=property(world,heap.data(heap.Key.Symbol(1),v.Value.Text(text.code_units("DOMException")),false,false,true));
    return getter(getter(getter(tagged,"name"),"message"),"code");
}
fn create(world:World,name:String,code:u32)->Allocated {
    let allocated=heap.allocate(world.library.machine.objects,heap.Object{..heap.empty(),prototype:Some(world.state.prototype),error:true});
    let entry=Entry{object:allocated.id,name:text.code_units(name),message:[],code:code};
    return Allocated{world:World{state:State{..world.state,entries:world.state.entries.concat([entry])},library:library.State{..world.library,machine:m.State{..world.library.machine,objects:allocated.objects}}},value:v.Value.Object(allocated.id)};
}
fn handles(state:State,request:library.Request)->Bool {return request.key==state.owner && foldl(state.getters,false,fn(id)=>fn(found)=>found || id==request.function);}
fn serve(world:World,request:library.Request)->World {
    if world.state.schema!=1 || !handles(world.state,request) || !library.ticket(world.library,request.ticket) {return fault(world);}
    let entry:Option<Entry>=heap.identity(request.receiver).fold(fn(id)=>foldl(world.state.entries,None,fn(entry)=>fn(found)=>if entry.object==id {Some(entry)} else {found}),fn(unit)=>None);
    let result=entry.fold(fn(entry)=>library.reply(world.library,request.ticket,if request.function==world.state.getters.at_or(0,0) {v.Value.Text(entry.name)} else {
        if request.function==world.state.getters.at_or(1,0) {v.Value.Text(entry.message)} else {v.Value.Number(f64_from_u32(entry.code))}
    },false),fn(unit)=>library.fail(world.library,request.ticket,c.Failure.Type));
    return result.fold(fn(input)=>World{..world,library:input},fn(error)=>fault(world));
}
