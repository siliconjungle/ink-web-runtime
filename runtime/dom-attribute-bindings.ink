module Ink.Web.DOMAttributeBindings;
import "library-machine.ink" as library;
import "library-arguments.ink" as arguments;
import "dom-exceptions.ink" as exceptions;
import "dom-attributes.ink" as attributes;
import "dom-error.ink" as errors;
import "dom-tree.ink" as tree;
import "machine.ink" as m;
import "heap.ink" as heap;
import "object.ink" as objects;
import "value.ink" as v;
import "completion.ink" as c;

// Element attribute methods over ordinary DOM data. The embedding supplies a
// privately branded node ID. Arguments finish conversion before validation or
// mutation. Nested callbacks retain one shared heap/store and per-call jobs.
// Attr/live collections, Trusted Types and reaction/observer hooks remain open.
record State { schema:u32, arguments:arguments.State, exceptions:exceptions.State, }
record World { state:State, library:library.State, store:tree.Store, }
record Listing { objects:List<heap.Object>, id:u64, index:u32, }
fn start(input:library.State,store:tree.Store,owner:u32)->World {
    let next=exceptions.start(input,owner);
    return World{state:State{schema:1,arguments:arguments.empty(),exceptions:next.state},library:next.library,store:store};
}
fn fault(world:World)->World {return World{..world,library:library.State{..world.library,waiting:None,machine:m.fault(world.library.machine,c.Failure.InvalidState)}};}
fn reply(world:World,request:library.Request,value:v.Value,throwing:Bool)->World {
    return library.reply(world.library,request.ticket,value,throwing).fold(fn(input)=>World{..world,library:input},fn(error)=>fault(world));
}
fn type_error(world:World,request:library.Request)->World {return library.fail(world.library,request.ticket,c.Failure.Type).fold(fn(input)=>World{..world,library:input},fn(error)=>fault(world));}
fn exceptional(world:World,request:library.Request,name:String,code:u32)->World {
    let allocated=exceptions.create(exceptions.World{state:world.state.exceptions,library:world.library},name,code);
    return reply(World{..world,state:State{..world.state,exceptions:allocated.world.state},library:allocated.world.library},request,allocated.value,true);
}
fn error(world:World,request:library.Request,error:errors.Error)->World {
    return match error {
        errors.Error.InvalidCharacter=>exceptional(world,request,"InvalidCharacterError",5),
        errors.Error.Namespace=>exceptional(world,request,"NamespaceError",14),
        errors.Error.IndexSize=>exceptional(world,request,"IndexSizeError",1),
        errors.Error.Type=>type_error(world,request),errors.Error.Tree(error)=>fault(world),
    };
}
fn handles_exception(state:State,request:library.Request)->Bool {return exceptions.handles(state.exceptions,request);}
fn serve_exception(world:World,request:library.Request)->World {
    let next=exceptions.serve(exceptions.World{state:world.state.exceptions,library:world.library},request);
    return World{..world,state:State{..world.state,exceptions:next.state},library:next.library};
}
fn units(values:List<v.Value>,index:u32)->List<u32> {return match values.at_or(index,v.Value.Undefined) {v.Value.Text(units)=>units,v.Value.Undefined=>[],v.Value.Null=>[],v.Value.Boolean(payload)=>[],v.Value.Number(payload)=>[],v.Value.BigInteger(payload)=>[],v.Value.Symbol(payload)=>[],v.Value.Object(payload)=>[]};}
fn nullable(values:List<v.Value>,index:u32)->Option<List<u32>> {return if values.at_or(index,v.Value.Undefined)==v.Value.Null {None} else {Some(units(values,index))};}
fn string(world:World,request:library.Request,result:Result<Option<List<u32>>,errors.Error>,has:Bool)->World {
    return result.fold(fn(found)=>reply(world,request,if has {v.Value.Boolean(found!=None)} else {found.fold(fn(units)=>v.Value.Text(units),fn(unit)=>v.Value.Null)},false),fn(failure)=>error(world,request,failure));
}
fn mutation(world:World,request:library.Request,result:Result<tree.Mutation,errors.Error>)->World {return result.fold(fn(changed)=>reply(World{..world,store:changed.store},request,v.Value.Undefined,false),fn(failure)=>error(world,request,failure));}
fn list_item(state:Listing,name:List<u32>)->Listing {
    let changed=heap.define(state.objects,state.id,heap.data(objects.key(state.index),v.Value.Text(name),true,true,true));
    return Listing{..state,objects:changed.objects,index:state.index+1};
}
fn array_result(world:World,request:library.Request,names:List<List<u32>>)->World {
    let allocated=heap.array(world.library.machine.objects,length(names));
    let result=foldl(names,Listing{objects:allocated.objects,id:allocated.id,index:0},fn(name)=>fn(state)=>list_item(state,name));
    return reply(World{..world,library:library.State{..world.library,machine:m.State{..world.library.machine,objects:result.objects}}},request,v.Value.Object(result.id),false);
}
fn execute(world:World,request:library.Request,node:u32,operation:u32,values:List<v.Value>)->World {
    if operation==15 || operation==18 {return string(world,request,attributes.get(world.store,node,units(values,0)),operation==18);}
    if operation==16 {return mutation(world,request,attributes.set(world.store,node,units(values,0),units(values,1)));}
    if operation==17 {return mutation(world,request,attributes.remove(world.store,node,units(values,0)));}
    if operation==19 {
        let force:Option<Bool>=if values.at_or(1,v.Value.Undefined)==v.Value.Undefined {None} else {Some(v.truthy(values.at_or(1,v.Value.Undefined)))};
        return attributes.toggle(world.store,node,units(values,0),force).fold(fn(changed)=>reply(World{..world,store:changed.store},request,v.Value.Boolean(changed.present),false),fn(failure)=>error(world,request,failure));
    }
    if operation==20 || operation==23 {return string(world,request,attributes.get_ns(world.store,node,nullable(values,0),units(values,1)),operation==23);}
    if operation==21 {return mutation(world,request,attributes.set_ns(world.store,node,nullable(values,0),units(values,1),units(values,2)));}
    if operation==22 {return mutation(world,request,attributes.remove_ns(world.store,node,nullable(values,0),units(values,1)));}
    if operation==24 {return attributes.attribute_names(world.store,node).fold(fn(names)=>array_result(world,request,names),fn(failure)=>error(world,request,failure));}
    if operation==25 {return reply(world,request,v.Value.Boolean(length(tree.at(world.store,node).data.attributes)!=0),false);}
    return fault(world);
}
fn required(operation:u32)->u32 {return if operation==24 || operation==25 {0} else {if operation==21 {3} else {if operation==16 || operation==20 || operation==22 || operation==23 {2} else {1}}};}
fn types(operation:u32)->List<u32> {
    if operation==24 || operation==25 {return [];}
    if operation==19 {return [0,3];}
    if operation==21 {return [1,0,0];}
    if operation==20 || operation==22 || operation==23 {return [1,0];}
    return if operation==16 {[0,0]} else {[0]};
}
fn serve(program:m.Program,world:World,request:library.Request,node:u32,operation:u32)->World {
    if world.state.schema!=1 || operation<15 || operation>25 || !tree.valid(world.store,node) {return fault(world);}
    if tree.at(world.store,node).data.kind!=1 || length(request.arguments)<required(operation) {return type_error(world,request);}
    let next=arguments.convert(program,world.state.arguments,world.library,request,types(operation));
    let world=World{..world,state:State{..world.state,arguments:next.state},library:next.library};
    return if !next.ready {world} else {if next.throwing {reply(world,request,next.value,true)} else {execute(world,request,node,operation,next.values)}};
}
