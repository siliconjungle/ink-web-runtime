module Ink.Web.Modules;
import "machine.ink" as m;
import "environment.ink" as e;
import "value.ink" as v;
import "completion.ink" as c;
import "heap.ink" as h;
import "namespace.ink" as namespaces;

record Module { instantiate:u32, evaluate:u32, }
record Import { environment:u32, key:u32, target_environment:u32, target_key:u32, }
record Export { environment:u32, key:u32, }
record NamespaceExport { name:u32, target_environment:u32, target_key:u32, }
record Namespace { environment:u32, key:u32, exports:List<NamespaceExport>, }
record Project { program:m.Program, modules:List<Module>, imports:List<Import>, exports:List<Export>, namespaces:List<Namespace>, order:List<u32>, }
// Exact source-metadata decoding avoids a record-expression AST per linked
// binding. Word pairs retain every U32 field; no source name/index is narrowed.
fn metadata_low(word:u64)->u32 {return word_narrow_u64_to_u32(word & 4294967295);}
fn metadata_high(word:u64)->u32 {return word_narrow_u64_to_u32(wrapping_shr(word,32));}
fn module_words(words:List<u64>)->List<Module> {
    let initial:Buffer<Module>=buffer([]);
    return foldl(words,initial,fn(word)=>fn(items)=>items.push(Module{instantiate:metadata_low(word),evaluate:metadata_high(word)})).freeze();
}
fn export_words(words:List<u64>)->List<Export> {
    let initial:Buffer<Export>=buffer([]);
    return foldl(words,initial,fn(word)=>fn(items)=>items.push(Export{environment:metadata_low(word),key:metadata_high(word)})).freeze();
}
fn import_words(words:List<u64>)->List<Import> {
    let initial:Buffer<Import>=buffer([]);
    return repeat_until(wrapping_shr(length(words),1),initial,fn(items)=>false,fn(index)=>fn(items)=>items.push(Import{
        environment:metadata_low(words.at_or(index*2,0)),key:metadata_high(words.at_or(index*2,0)),
        target_environment:metadata_low(words.at_or(index*2+1,0)),target_key:metadata_high(words.at_or(index*2+1,0))})).freeze();
}
fn namespace_export_words(words:List<u64>)->List<NamespaceExport> {
    let initial:Buffer<NamespaceExport>=buffer([]);
    return repeat_until(wrapping_shr(length(words),1),initial,fn(items)=>false,fn(index)=>fn(items)=>items.push(NamespaceExport{
        name:metadata_low(words.at_or(index*2,0)),target_environment:metadata_high(words.at_or(index*2,0)),
        target_key:metadata_low(words.at_or(index*2+1,0))})).freeze();
}
fn namespace_select(exports:List<NamespaceExport>,indices:List<u32>)->List<NamespaceExport> {
    let initial:Buffer<NamespaceExport>=buffer([]);
    return foldl(indices,initial,fn(index)=>fn(items)=>items.push(exports.at_or(index,missing_namespace_export()))).freeze();
}
// Phases: 0 instantiate every module, 1 install indirect bindings, 2 evaluate
// dependencies, 3 initialized/invoked, 4 failed initialization. Module-level
// Done is intermediate until the complete dependency evaluation finishes.
// Phases 5/6 allocate all cached namespaces then install their live properties.
// Allocation precedes population so cyclic namespace re-exports have cells.
record State { machine:m.State, phase:u32, cursor:u32, item:u32, work:Int, }
fn missing_module()->Module {return Module{instantiate:4294967295,evaluate:4294967295};}
fn missing_import()->Import {return Import{environment:4294967295,key:0,target_environment:4294967295,target_key:0};}
fn missing_export()->Export {return Export{environment:4294967295,key:0};}
fn missing_namespace()->Namespace {return Namespace{environment:4294967295,key:0,exports:[]};}
fn missing_namespace_export()->NamespaceExport {return NamespaceExport{name:0,target_environment:4294967295,target_key:0};}
fn enter(state:m.State,environment:u32,pc:u32)->m.State {
    return m.State{..state,environment:environment,pc:pc,status:m.Status.Running,result:v.Value.Undefined};
}
fn allocate_environment(state:m.State)->m.State {
    let next=e.create(state.environments,0,true);
    return m.State{..state,environments:next.environments};
}
fn start(project:Project)->State {
    return start_machine(project,m.start(project.program));
}
fn start_web_strict(project:Project)->State {
    return start_machine(project,m.start_web_strict(project.program));
}
fn start_machine(project:Project,machine:m.State)->State {
    let ready=repeat_until(length(project.modules),machine,fn(state)=>length(state.environments)>=length(project.modules)+1,
        fn(index)=>fn(state)=>allocate_environment(state));
    return if length(project.modules)==0 {State{machine:m.fault(ready,c.Failure.InvalidState),phase:4,cursor:0,item:0,work:0}} else {
        State{machine:enter(ready,1,project.modules.at_or(0,missing_module()).instantiate),phase:0,cursor:0,item:0,work:0}
    };
}
fn terminal(state:State)->Bool {
    return state.phase==4 || state.machine.status==m.Status.Thrown || state.machine.status==m.Status.Fault ||
        (state.phase==3 && state.machine.status!=m.Status.Running);
}
fn install(state:State,item:Import)->State {
    let target=e.resolve(state.machine.environments,item.target_environment,item.target_key);
    return target.fold(fn(reference)=>
        install_result(state,e.import_binding(state.machine.environments,item.environment,item.key,reference)),
        fn(error)=>State{..state,machine:m.fault(state.machine,error),phase:4});
}
fn install_result(state:State,updated:e.Updated)->State {
    return updated.failure.fold(fn(error)=>State{..state,machine:m.fault(state.machine,error),phase:4},fn(unit)=>
        State{..state,machine:m.State{..state.machine,environments:updated.environments},cursor:state.cursor+1});
}
fn allocate_namespace(state:State,item:Namespace)->State {
    let allocated=namespaces.allocate(state.machine.objects);
    let declared=e.declare(state.machine.environments,item.environment,item.key,false,true,v.Value.Object(allocated.id));
    return declared.failure.fold(fn(error)=>State{..state,machine:m.fault(state.machine,error),phase:4},fn(unit)=>
        State{..state,machine:m.State{..state.machine,objects:allocated.objects,environments:declared.environments},cursor:state.cursor+1});
}
fn expose_namespace(project:Project,state:State,namespace:Namespace,item:NamespaceExport)->State {
    return e.read(state.machine.environments,namespace.environment,namespace.key).fold(fn(value)=>match value {
        v.Value.Object(id)=>e.resolve(state.machine.environments,item.target_environment,item.target_key).fold(fn(reference)=>
            exposed_namespace(state,namespaces.expose(state.machine.objects,id,h.Key.Text(project.program.names.at_or(item.name,[])),reference)),
            fn(error)=>State{..state,machine:m.fault(state.machine,error),phase:4}),
        v.Value.Undefined=>namespace_fault(state),v.Value.Null=>namespace_fault(state),v.Value.Boolean(b)=>namespace_fault(state),
        v.Value.Number(n)=>namespace_fault(state),v.Value.BigInteger(n)=>namespace_fault(state),v.Value.Text(s)=>namespace_fault(state),v.Value.Symbol(id)=>namespace_fault(state),
    },fn(error)=>State{..state,machine:m.fault(state.machine,error),phase:4});
}
fn namespace_fault(state:State)->State {return State{..state,machine:m.fault(state.machine,c.Failure.InvalidState),phase:4};}
fn exposed_namespace(state:State,updated:h.Mutation)->State {
    return updated.failure.fold(fn(error)=>State{..state,machine:m.fault(state.machine,error),phase:4},fn(unit)=>
        State{..state,machine:m.State{..state.machine,objects:updated.objects},item:state.item+1});
}
fn populate_namespace(project:Project,state:State)->State {
    let namespace=project.namespaces.at_or(state.cursor,missing_namespace());
    return if state.cursor>=length(project.namespaces) {State{..state,phase:1,cursor:0,item:0}} else {
        if state.item>=length(namespace.exports) {State{..state,cursor:state.cursor+1,item:0}} else {
            expose_namespace(project,state,namespace,namespace.exports.at_or(state.item,missing_namespace_export()))
        }
    };
}
fn begin_evaluation(project:Project,state:State,cursor:u32)->State {
    let id=project.order.at_or(cursor,4294967295);
    return if cursor>=length(project.order) {State{..state,phase:3,cursor:0}} else {
        if id>=length(project.modules) {State{..state,phase:4,machine:m.fault(state.machine,c.Failure.InvalidState)}} else {
            State{..state,phase:2,cursor:cursor,machine:enter(state.machine,id+1,project.modules.at_or(id,missing_module()).evaluate)}
        }
    };
}
fn transition(project:Project,state:State)->State {
    if state.phase==0 {
        let next=state.cursor+1;
        return if next>=length(project.modules) {State{..state,phase:5,cursor:0}} else {
            State{..state,cursor:next,machine:enter(state.machine,next+1,project.modules.at_or(next,missing_module()).instantiate)}
        };
    }
    if state.phase==2 {return begin_evaluation(project,state,state.cursor+1);}
    return State{..state,phase:4,machine:m.fault(state.machine,c.Failure.InvalidState)};
}
fn step(project:Project,state:State)->State {
    if terminal(state) {return state;}
    let next=State{..state,work:state.work+1};
    if state.phase==5 {return if state.cursor>=length(project.namespaces) {State{..next,phase:6,cursor:0,item:0}} else {
        allocate_namespace(next,project.namespaces.at_or(state.cursor,missing_namespace()))
    };}
    if state.phase==6 {return populate_namespace(project,next);}
    if state.phase==1 {return if state.cursor>=length(project.imports) {begin_evaluation(project,next,0)} else {
        install(next,project.imports.at_or(state.cursor,missing_import()))
    };}
    if state.machine.status==m.Status.Done {return transition(project,next);}
    return State{..next,machine:m.step(project.program,state.machine)};
}
fn advance(project:Project,state:State,budget:u32)->State {
    return repeat_until(budget,state,fn(state)=>terminal(state),fn(index)=>fn(state)=>step(project,state));
}
fn invoke(project:Project,state:State,key:u32,arguments:List<v.Value>)->State {
    let binding=project.exports.at_or(key,missing_export());
    return if state.phase==4 || (state.phase!=3 && (state.machine.status==m.Status.Thrown || state.machine.status==m.Status.Fault)) {state} else {
        if state.phase!=3 || key>=length(project.exports) {State{..state,phase:4,machine:m.fault(state.machine,c.Failure.InvalidState)}} else {
            State{..state,machine:m.invoke_at(project.program,state.machine,binding.environment,binding.key,arguments)}
        }
    };
}
fn read_export(project:Project,state:State,key:u32)->State {
    let binding=project.exports.at_or(key,missing_export());
    if state.phase==4 || (state.phase!=3 && (state.machine.status==m.Status.Thrown || state.machine.status==m.Status.Fault)) {return state;}
    return if state.phase!=3 || state.machine.status==m.Status.Running || key>=length(project.exports) {
        State{..state,phase:4,machine:m.fault(state.machine,c.Failure.InvalidState)}
    } else {
        e.read(state.machine.environments,binding.environment,binding.key).fold(fn(value)=>
            State{..state,machine:m.State{..state.machine,status:m.Status.Done,result:value,failure:None}},
            fn(error)=>State{..state,machine:m.failure(state.machine,error)})
    };
}
fn observe(state:State)->m.Observation {
    let observation=m.observe(state.machine);
    return if state.phase!=3 && state.phase!=4 && state.machine.status!=m.Status.Thrown && state.machine.status!=m.Status.Fault {
        m.Observation{..observation,status:0}
    } else {observation};
}
