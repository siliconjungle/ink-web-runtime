module Ink.Web.Environment;
import "value.ink" as v;
import "completion.ink" as c;

// Shared mutable lexical bindings are addressed by stable environment/slot IDs.
// Copying a closure copies an ID, not its captured binding values.
record Reference { environment:u32, slot:u32, }
record Binding { key:u32, initialized:Bool, mutable:Bool, value:v.Value, indirect:Option<Reference>, }
record Environment { parent:Option<u32>, function_scope:Bool, bindings:List<Binding>, }
record Created { environments:List<Environment>, id:u32, }
record Updated { environments:List<Environment>, failure:Option<c.Failure>, }
record Search { current:Option<u32>, found:Option<Reference>, invalid:Bool, }
record LocalSearch { index:u32, found:Option<u32>, }
record VarSearch { current:Option<u32>, found:Option<u32>, invalid:Bool, }
record Validation { index:u32, valid:Bool, }

fn empty()->Environment { return Environment{parent:None,function_scope:true,bindings:[]}; }
fn missing()->Binding {
    return Binding{key:0,initialized:false,mutable:false,value:v.Value.Undefined,indirect:None};
}
fn root()->List<Environment> { return [empty()]; }
fn create(environments:List<Environment>,parent:u32,function_scope:Bool)->Created {
    let id=length(environments);
    let environment=Environment{parent:Some(parent),function_scope:function_scope,bindings:[]};
    return Created{environments:environments.concat([environment]),id:id};
}
fn valid_parents(environments:List<Environment>)->Bool {
    let result=foldl(environments,Validation{index:0,valid:true},fn(environment)=>fn(state)=>
        Validation{index:state.index+1,valid:state.valid &&
            environment.parent.fold(fn(parent)=>parent<state.index,fn(unit)=>state.index==0)});
    return result.valid && length(environments)>0;
}

fn local_step(bindings:List<Binding>,key:u32,state:LocalSearch)->LocalSearch {
    let binding=bindings.at_or(state.index,missing());
    return LocalSearch{index:state.index+1,found:if binding.key==key {Some(state.index)} else {None}};
}
fn local(bindings:List<Binding>,key:u32)->Option<u32> {
    let state=repeat_until(length(bindings),LocalSearch{index:0,found:None},fn(state)=>state.found.fold(fn(item)=>true,fn(unit)=>false),
        fn(index)=>fn(state)=>local_step(bindings,key,state));
    return state.found;
}
fn search_step(environments:List<Environment>,key:u32,state:Search)->Search {
    return state.current.fold(fn(id)=>search_at(environments,key,id),fn(unit)=>state);
}
fn search_at(environments:List<Environment>,key:u32,id:u32)->Search {
    let environment=environments.at_or(id,empty());
    let found=local(environment.bindings,key).map(fn(slot)=>Reference{environment:id,slot:slot});
    return Search{current:environment.parent,found:found,invalid:id>=length(environments)};
}
fn resolve(environments:List<Environment>,start:u32,key:u32)->Result<Reference,c.Failure> {
    let state=repeat_until(length(environments),Search{current:Some(start),found:None,invalid:false},
        fn(state)=>state.found.fold(fn(item)=>true,fn(unit)=>false) || !state.current.fold(fn(item)=>true,fn(unit)=>false) || state.invalid,
        fn(index)=>fn(state)=>search_step(environments,key,state));
    return if state.invalid {Err(c.Failure.InvalidState)} else {
        state.found.fold(fn(reference)=>Ok(reference),fn(unit)=>
            if state.current.fold(fn(item)=>true,fn(unit)=>false) {Err(c.Failure.InvalidState)} else {Err(c.Failure.Reference)})
    };
}

fn get(environments:List<Environment>,reference:Reference)->Result<v.Value,c.Failure> {
    let environment=environments.at_or(reference.environment,empty());
    let binding=environment.bindings.at_or(reference.slot,missing());
    return if reference.environment>=length(environments) || reference.slot>=length(environment.bindings) {
        Err(c.Failure.InvalidState)
    } else {if binding.indirect==None {
        if binding.initialized {Ok(binding.value)} else {Err(c.Failure.Reference)}
    } else {binding.indirect.fold(fn(target)=>get_direct(environments,target),fn(unit)=>Err(c.Failure.InvalidState))}};
}
// The linker resolves re-export/import chains to their original local cell.
// Indirect-to-indirect pointers are rejected rather than silently recursed.
fn get_direct(environments:List<Environment>,reference:Reference)->Result<v.Value,c.Failure> {
    let environment=environments.at_or(reference.environment,empty());
    let binding=environment.bindings.at_or(reference.slot,missing());
    return if reference.environment>=length(environments) || reference.slot>=length(environment.bindings) || binding.indirect!=None {
        Err(c.Failure.InvalidState)
    } else {if binding.initialized {Ok(binding.value)} else {Err(c.Failure.Reference)}};
}
fn read(environments:List<Environment>,start:u32,key:u32)->Result<v.Value,c.Failure> {
    return resolve(environments,start,key).fold(fn(reference)=>get(environments,reference),fn(error)=>Err(error));
}
fn rejected(environments:List<Environment>,failure:c.Failure)->Updated {
    return Updated{environments:environments,failure:Some(failure)};
}
fn replace(environments:List<Environment>,reference:Reference,binding:Binding)->Updated {
    let environment=environments.at_or(reference.environment,empty());
    let bindings=buffer(environment.bindings).set(reference.slot,binding).freeze();
    let next=Environment{..environment,bindings:bindings};
    return Updated{environments:buffer(environments).set(reference.environment,next).freeze(),failure:None};
}
fn declare(environments:List<Environment>,id:u32,key:u32,mutable:Bool,initialized:Bool,value:v.Value)->Updated {
    let environment=environments.at_or(id,empty());
    let binding=Binding{key:key,initialized:initialized,mutable:mutable,value:value,indirect:None};
    let next=Environment{..environment,bindings:environment.bindings.concat([binding])};
    return if id>=length(environments) {rejected(environments,c.Failure.InvalidState)} else {
        if local(environment.bindings,key).fold(fn(item)=>true,fn(unit)=>false) {rejected(environments,c.Failure.Syntax)} else {
            Updated{environments:buffer(environments).set(id,next).freeze(),failure:None}
        }
    };
}
fn import_binding(environments:List<Environment>,id:u32,key:u32,target:Reference)->Updated {
    let environment=environments.at_or(target.environment,empty());
    let binding=environment.bindings.at_or(target.slot,missing());
    return if target.environment>=length(environments) || target.slot>=length(environment.bindings) || binding.indirect!=None {
        rejected(environments,c.Failure.InvalidState)
    } else {import_declared(environments,id,key,target,declare(environments,id,key,false,true,v.Value.Undefined))};
}
fn import_declared(environments:List<Environment>,id:u32,key:u32,target:Reference,declared:Updated)->Updated {
    return declared.failure.fold(fn(error)=>declared,fn(unit)=>
            local(declared.environments.at_or(id,empty()).bindings,key).fold(fn(slot)=>
                replace(declared.environments,Reference{environment:id,slot:slot},Binding{key:key,initialized:true,mutable:false,value:v.Value.Undefined,indirect:Some(target)}),
                fn(unit)=>rejected(environments,c.Failure.InvalidState)));
}
fn initialize(environments:List<Environment>,reference:Reference,value:v.Value)->Updated {
    let environment=environments.at_or(reference.environment,empty());
    let binding=environment.bindings.at_or(reference.slot,missing());
    return if reference.environment>=length(environments) || reference.slot>=length(environment.bindings) {
        rejected(environments,c.Failure.InvalidState)
    } else {if binding.initialized {rejected(environments,c.Failure.InvalidState)} else {
        replace(environments,reference,Binding{..binding,initialized:true,value:value})
    }};
}
fn set(environments:List<Environment>,reference:Reference,value:v.Value)->Updated {
    let environment=environments.at_or(reference.environment,empty());
    let binding=environment.bindings.at_or(reference.slot,missing());
    return if reference.environment>=length(environments) || reference.slot>=length(environment.bindings) {
        rejected(environments,c.Failure.InvalidState)
    } else {if !binding.initialized {rejected(environments,c.Failure.Reference)} else {
        if !binding.mutable {rejected(environments,c.Failure.Type)} else {replace(environments,reference,Binding{..binding,value:value})}
    }};
}
fn assign(environments:List<Environment>,start:u32,key:u32,value:v.Value)->Updated {
    return resolve(environments,start,key).fold(fn(reference)=>set(environments,reference,value),fn(error)=>rejected(environments,error));
}

fn var_step(environments:List<Environment>,state:VarSearch)->VarSearch {
    return state.current.fold(fn(id)=>var_at(environments,id),fn(unit)=>state);
}
fn var_at(environments:List<Environment>,id:u32)->VarSearch {
    let environment=environments.at_or(id,empty());
    return VarSearch{current:environment.parent,found:if environment.function_scope {Some(id)} else {None},invalid:id>=length(environments)};
}
fn var_environment(environments:List<Environment>,start:u32)->Result<u32,c.Failure> {
    let state=repeat_until(length(environments),VarSearch{current:Some(start),found:None,invalid:false},
        fn(state)=>state.found.fold(fn(item)=>true,fn(unit)=>false) || !state.current.fold(fn(item)=>true,fn(unit)=>false) || state.invalid,
        fn(index)=>fn(state)=>var_step(environments,state));
    return if state.invalid {Err(c.Failure.InvalidState)} else {
        state.found.fold(fn(id)=>Ok(id),fn(unit)=>Err(c.Failure.InvalidState))
    };
}
fn declare_var(environments:List<Environment>,start:u32,key:u32)->Updated {
    return var_environment(environments,start).fold(fn(id)=>
        if local(environments.at_or(id,empty()).bindings,key).fold(fn(item)=>true,fn(unit)=>false) {Updated{environments:environments,failure:None}}
        else {declare(environments,id,key,true,true,v.Value.Undefined)},
        fn(error)=>rejected(environments,error));
}
