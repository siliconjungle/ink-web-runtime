module Ink.Web.DOMBindings;
import "library-machine.ink" as library;
import "library-conversion.ink" as conversion;
import "machine.ink" as m;
import "heap.ink" as heap;
import "value.ink" as value;
import "completion.ink" as completion;
import "dom-tree.ink" as tree;
import "document.ink" as document;
import "dom-character-data.ink" as characters;
import "dom-attribute-bindings.ink" as attributes;
import "text.ink" as text;

// Ordinary one-realm DOM bindings. Compiler frontends/backends know no DOM
// names. Registry/cache identity, not the visible prototype, supplies branding.
// This initial member set is not the complete DOM/HTML interface surface:
// HTML element subclasses, constructors, Attr/live collections, observers,
// custom-element reactions, cross-realm/security and Trusted Types stay open.
record Wrapper { node:u32, object:u64, }
record Handler { object:u64, operation:u32, }
record Prototypes { objects:List<heap.Object>, ids:List<u64>, }
record Realm { schema:u32, library:library.State, store:tree.Store, owner:u32, wrappers:List<Wrapper>, handlers:List<Handler>, prototypes:List<u64>, attributes:attributes.State, }
record Allocated { realm:Realm, value:value.Value, }
record Method { name:String, operation:u32, arity:u32, }

fn fault(realm:Realm,error:completion.Failure)->Realm {
    return Realm{..realm,library:library.State{..realm.library,waiting:None,machine:m.fault(realm.library.machine,error)}};
}
fn prototype(seed:Prototypes,parent:u32)->Prototypes {
    let object=heap.allocate(seed.objects,heap.Object{..heap.empty(),prototype:Some(if parent==4294967295 {0} else {seed.ids.at_or(parent,0)})});
    return Prototypes{objects:object.objects,ids:seed.ids.concat([object.id])};
}
fn start(state:library.State,store:tree.Store,owner:u32)->Realm {
    // EventTarget, Node, Document, DocumentFragment, Element, CharacterData,
    // Text, CDATASection, Comment, ProcessingInstruction, DocumentType bases.
    let parents:List<u32>=[4294967295,0,1,1,1,1,5,6,5,5,1];
    let seed=foldl(parents,Prototypes{objects:state.machine.objects,ids:[]},fn(parent)=>fn(seed)=>prototype(seed,parent));
    let initial=attributes.start(library.State{..state,machine:m.State{..state.machine,objects:seed.objects}},store,owner);
    let base=Realm{schema:2,library:initial.library,store:store,owner:owner,wrappers:[],handlers:[],prototypes:seed.ids,attributes:initial.state};
    if state.schema!=1 || state.machine.status==m.Status.Fault {return fault(base,completion.Failure.InvalidState);}
    let doc=method(base,2,"getElementById",1,1);
    let fragment=method(doc,3,"getElementById",2,1);
    let node_type=attribute(fragment,"nodeType",3,0);
    let content=attribute(node_type,"textContent",4,5);
    let owner_document=attribute(content,"ownerDocument",6,0);
    let parent=attribute(owner_document,"parentNode",7,0);
    let first=attribute(parent,"firstChild",8,0);
    let last=attribute(first,"lastChild",9,0);
    let previous=attribute(last,"previousSibling",10,0);
    let next=attribute(previous,"nextSibling",11,0);
    let name=attribute(next,"nodeName",12,0);
    let members=attribute(name,"nodeValue",13,14);
    let methods=[Method{name:"getAttribute",operation:15,arity:1},Method{name:"setAttribute",operation:16,arity:2},
        Method{name:"removeAttribute",operation:17,arity:1},Method{name:"hasAttribute",operation:18,arity:1},Method{name:"toggleAttribute",operation:19,arity:1},
        Method{name:"getAttributeNS",operation:20,arity:2},Method{name:"setAttributeNS",operation:21,arity:3},Method{name:"removeAttributeNS",operation:22,arity:2},
        Method{name:"hasAttributeNS",operation:23,arity:2},Method{name:"getAttributeNames",operation:24,arity:0},Method{name:"hasAttributes",operation:25,arity:0}];
    return foldl(methods,members,fn(item)=>fn(realm)=>method(realm,4,item.name,item.operation,item.arity));
}
fn allocated_function(realm:Realm,operation:u32,allocated:library.Allocated)->Allocated {
    let id=heap.identity(allocated.value).fold(fn(id)=>id,fn(unit)=>0);
    return Allocated{realm:Realm{..realm,library:allocated.state,handlers:realm.handlers.concat([Handler{object:id,operation:operation}])},value:allocated.value};
}
fn function(realm:Realm,operation:u32,name:List<u32>,arity:u32)->Allocated {
    return library.register(realm.library,realm.owner,name,arity).fold(fn(allocated)=>allocated_function(realm,operation,allocated),
        fn(error)=>Allocated{realm:fault(realm,error),value:value.Value.Undefined});
}
fn define(realm:Realm,prototype:u64,property:heap.Property)->Realm {
    let changed=heap.define(realm.library.machine.objects,prototype,property);
    let next=Realm{..realm,library:library.State{..realm.library,machine:m.State{..realm.library.machine,objects:changed.objects}}};
    return changed.failure.fold(fn(error)=>fault(next,error),fn(unit)=>next);
}
fn method(realm:Realm,prototype:u32,name:String,operation:u32,arity:u32)->Realm {
    let allocated=function(realm,operation,text.code_units(name),arity);
    return define(allocated.realm,realm.prototypes.at_or(prototype,0),heap.property(text.code_units(name),allocated.value,true,true,true));
}
fn attribute(realm:Realm,name:String,getter:u32,setter:u32)->Realm {
    let get=function(realm,getter,text.code_units("get ").concat(text.code_units(name)),0);
    let set=if setter==0 {Allocated{realm:get.realm,value:value.Value.Undefined}} else {function(get.realm,setter,text.code_units("set ").concat(text.code_units(name)),1)};
    return define(set.realm,realm.prototypes.at_or(1,0),heap.accessor(heap.Key.Text(text.code_units(name)),get.value,set.value));
}
fn prototype_index(kind:u32)->Option<u32> {
    if kind==1 {return Some(4);}
    if kind==3 {return Some(6);}
    if kind==4 {return Some(7);}
    if kind==7 {return Some(9);}
    if kind==8 {return Some(8);}
    if kind==9 {return Some(2);}
    if kind==10 {return Some(10);}
    return if kind==11 {Some(3)} else {None};
}
fn wrapper(realm:Realm,node:u32)->Option<u64> {
    return foldl(realm.wrappers,None,fn(item)=>fn(found)=>if item.node==node {Some(item.object)} else {found});
}
fn receiver(realm:Realm,input:value.Value)->Option<u32> {
    return heap.identity(input).fold(fn(id)=>foldl(realm.wrappers,None,fn(item)=>fn(found)=>if item.object==id {Some(item.node)} else {found}),fn(unit)=>None);
}
fn wrap(realm:Realm,node:u32)->Allocated {
    if !tree.valid(realm.store,node) {return Allocated{realm:fault(realm,completion.Failure.InvalidState),value:value.Value.Undefined};}
    let cached=wrapper(realm,node);
    if cached!=None {return Allocated{realm:realm,value:value.Value.Object(cached.fold(fn(id)=>id,fn(unit)=>0))};}
    let prototype=prototype_index(tree.at(realm.store,node).data.kind);
    if prototype==None {return Allocated{realm:fault(realm,completion.Failure.Capability),value:value.Value.Undefined};}
    let allocated=heap.allocate(realm.library.machine.objects,heap.Object{..heap.empty(),prototype:Some(realm.prototypes.at_or(prototype.fold(fn(index)=>index,fn(unit)=>0),0))});
    return Allocated{realm:Realm{..realm,library:library.State{..realm.library,machine:m.State{..realm.library.machine,objects:allocated.objects}},wrappers:realm.wrappers.concat([Wrapper{node:node,object:allocated.id}])},value:value.Value.Object(allocated.id)};
}
fn expose(realm:Realm,key:u32,node:u32)->Result<Realm,completion.Failure> {
    let allocated=wrap(realm,node);
    if allocated.realm.library.machine.status==m.Status.Fault {return Err(completion.Failure.InvalidState);}
    return library.expose(allocated.realm.library,key,allocated.value).fold(fn(state)=>Ok(Realm{..allocated.realm,library:state}),fn(error)=>Err(error));
}
fn operation(realm:Realm,request:library.Request)->Option<u32> {
    return if request.key!=realm.owner {None} else {
        foldl(realm.handlers,None,fn(handler)=>fn(found)=>if handler.object==request.function {Some(handler.operation)} else {found})
    };
}
fn checked(realm:Realm,result:Result<library.State,completion.Failure>)->Realm {
    return result.fold(fn(state)=>Realm{..realm,library:state},fn(error)=>fault(realm,error));
}
fn reply(realm:Realm,request:library.Request,result:value.Value,throwing:Bool)->Realm {
    return checked(realm,library.reply(realm.library,request.ticket,result,throwing));
}
fn type_error(realm:Realm,request:library.Request)->Realm {return checked(realm,library.fail(realm.library,request.ticket,completion.Failure.Type));}
fn node_result(realm:Realm,request:library.Request,node:Option<u32>)->Realm {
    if node==None {return reply(realm,request,value.Value.Null,false);}
    let allocated=wrap(realm,node.fold(fn(node)=>node,fn(unit)=>0));
    if allocated.realm.library.machine.status==m.Status.Fault {return allocated.realm;}
    return reply(allocated.realm,request,allocated.value,false);
}
fn string_result(realm:Realm,request:library.Request,result:Option<List<u32>>)->Realm {
    return reply(realm,request,result.fold(fn(units)=>value.Value.Text(units),fn(unit)=>value.Value.Null),false);
}
fn node_name(realm:Realm,node:u32)->List<u32> {
    let entry=tree.at(realm.store,node);
    return if entry.data.kind==1 && entry.data.namespace==text.code_units("http://www.w3.org/1999/xhtml") && tree.at(realm.store,entry.document).html {
        entry.data.name.map(fn(unit)=>if unit>=97 && unit<=122 {unit-32} else {unit})
    } else {entry.data.name};
}
fn read(realm:Realm,request:library.Request,node:u32,operation:u32)->Realm {
    let entry=tree.at(realm.store,node);
    if operation==3 {return reply(realm,request,value.Value.Number(f64_from_u32(entry.data.kind)),false);}
    if operation==4 {return tree.snapshot(realm.store,node).fold(fn(snapshot)=>document.text_content(snapshot,node).fold(fn(result)=>string_result(realm,request,result),fn(error)=>fault(realm,completion.Failure.InvalidState)),fn(error)=>fault(realm,completion.Failure.InvalidState));}
    if operation==6 {return node_result(realm,request,if entry.data.kind==9 {None} else {Some(entry.document)});}
    if operation==7 {return node_result(realm,request,entry.data.parent);}
    if operation==8 {return node_result(realm,request,if length(entry.data.children)==0 {None} else {Some(entry.data.children.at_or(0,0))});}
    if operation==9 {return node_result(realm,request,if length(entry.data.children)==0 {None} else {Some(entry.data.children.at_or(length(entry.data.children)-1,0))});}
    if operation==10 {return node_result(realm,request,characters.previous(realm.store,node));}
    if operation==11 {return node_result(realm,request,tree.next_sibling(realm.store,node));}
    if operation==12 {return reply(realm,request,value.Value.Text(node_name(realm,node)),false);}
    if operation==13 {return characters.node_value(realm.store,node).fold(fn(result)=>string_result(realm,request,result),fn(error)=>fault(realm,completion.Failure.InvalidState));}
    return fault(realm,completion.Failure.InvalidState);
}
fn lookup(realm:Realm,request:library.Request,node:u32,units:List<u32>)->Realm {
    return tree.snapshot(realm.store,node).fold(fn(snapshot)=>document.element_by_id(snapshot,node,units).fold(
        fn(found)=>node_result(realm,request,found),fn(error)=>fault(realm,completion.Failure.InvalidState)),fn(error)=>fault(realm,completion.Failure.InvalidState));
}
fn set(realm:Realm,request:library.Request,node:u32,operation:u32,units:Option<List<u32>>)->Realm {
    let result=if operation==5 {characters.set_text_content(realm.store,node,units)} else {characters.set_node_value(realm.store,node,units)};
    return result.fold(fn(changed)=>reply(Realm{..realm,store:changed.store},request,value.Value.Undefined,false),fn(error)=>fault(realm,completion.Failure.InvalidState));
}
fn converted(realm:Realm,request:library.Request,node:u32,operation:u32,outcome:library.Outcome)->Realm {
    if outcome.throwing {return reply(realm,request,outcome.value,true);}
    return match outcome.value {
        value.Value.Text(units)=>if operation==1 || operation==2 {lookup(realm,request,node,units)} else {set(realm,request,node,operation,Some(units))},
        value.Value.Undefined=>fault(realm,completion.Failure.InvalidState),value.Value.Null=>fault(realm,completion.Failure.InvalidState),
        value.Value.Boolean(v)=>fault(realm,completion.Failure.InvalidState),value.Value.Number(v)=>fault(realm,completion.Failure.InvalidState),
        value.Value.BigInteger(v)=>fault(realm,completion.Failure.InvalidState),value.Value.Symbol(v)=>fault(realm,completion.Failure.InvalidState),value.Value.Object(v)=>fault(realm,completion.Failure.InvalidState),
    };
}
fn invoke(program:m.Program,realm:Realm,request:library.Request,node:u32,operation:u32)->Realm {
    // Receiver brand precedes arity checks and every observable conversion.
    let kind=tree.at(realm.store,node).data.kind;
    if (operation==1 && kind!=9) || (operation==2 && kind!=11) {return type_error(realm,request);}
    if operation!=1 && operation!=2 && operation!=5 && operation!=14 {return read(realm,request,node,operation);}
    if (operation==1 || operation==2) && length(request.arguments)==0 {return type_error(realm,request);}
    if request.callback!=None {return converted(realm,request,node,operation,request.callback.fold(fn(outcome)=>outcome,fn(unit)=>library.Outcome{throwing:true,value:value.Value.Undefined}));}
    let input=request.arguments.at_or(0,value.Value.Undefined);
    // Nullable DOMString maps null/undefined to null before ToString. Even a
    // Document no-op setter otherwise performs conversion before its DOM step.
    if (operation==5 || operation==14) && (input==value.Value.Null || input==value.Value.Undefined) {return set(realm,request,node,operation,None);}
    return checked(realm,conversion.string(program,realm.library,request.ticket,input));
}
fn serve(program:m.Program,realm:Realm,request:library.Request)->Realm {
    if realm.schema!=2 {return fault(realm,completion.Failure.InvalidState);}
    let input=attributes.World{state:realm.attributes,library:realm.library,store:realm.store};
    if attributes.handles_exception(realm.attributes,request) {
        let next=attributes.serve_exception(input,request);
        return Realm{..realm,attributes:next.state,library:next.library,store:next.store};
    }
    let action=operation(realm,request);
    if action==None || !library.ticket(realm.library,request.ticket) {return fault(realm,completion.Failure.InvalidState);}
    let node=receiver(realm,request.receiver);
    if node==None {return type_error(realm,request);}
    let id=node.fold(fn(id)=>id,fn(unit)=>0);
    if !tree.valid(realm.store,id) {return fault(realm,completion.Failure.InvalidState);}
    let operation=action.fold(fn(action)=>action,fn(unit)=>0);
    if operation>=15 {
        let next=attributes.serve(program,input,request,id,operation);
        return Realm{..realm,attributes:next.state,library:next.library,store:next.store};
    }
    return invoke(program,realm,request,id,operation);
}
