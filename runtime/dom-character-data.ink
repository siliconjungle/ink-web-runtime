module Ink.Web.DOMCharacterData;
import "document.ink" as data;
import "dom-tree.ink" as tree;
import "dom-error.ink" as errors;

// UTF-16 data/tree effects only. Mutation records, live ranges, parent
// children-changed hooks and ProcessingInstruction attribute-map updates are
// not implemented here. WebIDL coercions belong to the future JS bindings.
record Run { store:tree.Store, done:Bool, failure:Option<errors.Error>, }
record TextWalk { current:Option<u32>, value:List<u32>, failure:Option<errors.Error>, }
fn character(kind:u32)->Bool {return kind==3 || kind==4 || kind==7 || kind==8;}
fn text(kind:u32)->Bool {return kind==3 || kind==4;}
fn get(store:tree.Store,node:u32)->Result<tree.Entry,errors.Error> {
    return tree.get(store,node).fold(fn(entry)=>if character(entry.data.kind) {Ok(entry)} else {Err(errors.Error.Type)},fn(error)=>Err(errors.Error.Tree(error)));
}
fn substring_ready(entry:tree.Entry,offset:u32,count:u32)->Result<List<u32>,errors.Error> {
    if offset>length(entry.data.data) {return Err(errors.Error.IndexSize);}
    return Ok(entry.data.data.drop(offset).take(count));
}
fn substring(store:tree.Store,node:u32,offset:u32,count:u32)->Result<List<u32>,errors.Error> {
    return get(store,node).fold(fn(entry)=>substring_ready(entry,offset,count),fn(error)=>Err(error));
}
fn replace_ready(store:tree.Store,node:u32,entry:tree.Entry,offset:u32,count:u32,value:List<u32>)->Result<tree.Mutation,errors.Error> {
    let size=length(entry.data.data);
    if offset>size {return Err(errors.Error.IndexSize);}
    let removed=if count>size-offset {size-offset} else {count};
    if length(value)>4294967295-(size-removed) {return Err(errors.Error.Tree(tree.Failure.Capability));}
    let next=entry.data.data.take(offset).concat(value).concat(entry.data.data.drop(offset+removed));
    return Ok(tree.Mutation{store:tree.put_data(store,node,data.Node{..entry.data,data:next}),node:node});
}
fn replace(store:tree.Store,node:u32,offset:u32,count:u32,value:List<u32>)->Result<tree.Mutation,errors.Error> {
    return get(store,node).fold(fn(entry)=>replace_ready(store,node,entry,offset,count,value),fn(error)=>Err(error));
}
fn append(store:tree.Store,node:u32,value:List<u32>)->Result<tree.Mutation,errors.Error> {
    return get(store,node).fold(fn(entry)=>replace_ready(store,node,entry,length(entry.data.data),0,value),fn(error)=>Err(error));
}
fn set(store:tree.Store,node:u32,value:List<u32>)->Result<tree.Mutation,errors.Error> {
    return get(store,node).fold(fn(entry)=>replace_ready(store,node,entry,0,length(entry.data.data),value),fn(error)=>Err(error));
}
fn node_value(store:tree.Store,node:u32)->Result<Option<List<u32>>,errors.Error> {
    return tree.get(store,node).fold(fn(entry)=>Ok(if character(entry.data.kind) {Some(entry.data.data)} else {None}),fn(error)=>Err(errors.Error.Tree(error)));
}
fn set_node_value(store:tree.Store,node:u32,value:Option<List<u32>>)->Result<tree.Mutation,errors.Error> {
    return tree.get(store,node).fold(fn(entry)=>if character(entry.data.kind) {
        replace_ready(store,node,entry,0,length(entry.data.data),value.fold(fn(value)=>value,fn(unit)=>[]))
    } else {Ok(tree.Mutation{store:store,node:node})},fn(error)=>Err(errors.Error.Tree(error)));
}
fn replace_all(store:tree.Store,node:u32,document:u32,value:List<u32>)->Result<tree.Mutation,errors.Error> {
    if length(value)==0 {return errors.mutation(tree.replace_children(store,node,None));}
    return errors.mutation(tree.allocate_node(store,document,data.Node{..data.missing_node(),kind:3,name:[35,116,101,120,116],data:value})).fold(
        fn(created)=>errors.mutation(tree.replace_children(created.store,node,Some(created.node))),fn(error)=>Err(error));
}
fn set_text_content(store:tree.Store,node:u32,value:Option<List<u32>>)->Result<tree.Mutation,errors.Error> {
    return tree.get(store,node).fold(fn(entry)=>if entry.data.kind==1 || entry.data.kind==11 {
        replace_all(store,node,entry.document,value.fold(fn(value)=>value,fn(unit)=>[]))
    } else {set_node_value(store,node,value)},fn(error)=>Err(errors.Error.Tree(error)));
}
fn split_ready(store:tree.Store,node:u32,entry:tree.Entry,offset:u32)->Result<tree.Mutation,errors.Error> {
    if !text(entry.data.kind) {return Err(errors.Error.Type);}
    if offset>length(entry.data.data) {return Err(errors.Error.IndexSize);}
    return errors.mutation(tree.allocate_node(store,entry.document,data.Node{..data.missing_node(),kind:3,name:[35,116,101,120,116],data:entry.data.data.drop(offset)})).fold(
        fn(created)=>split_insert(created,node,entry,offset),fn(error)=>Err(error));
}
fn split_insert(created:tree.Mutation,node:u32,entry:tree.Entry,offset:u32)->Result<tree.Mutation,errors.Error> {
    let inserted=entry.data.parent.fold(fn(parent)=>tree.insert(created.store,parent,created.node,tree.next_sibling(created.store,node)),fn(unit)=>Ok(created.store));
    return inserted.fold(fn(store)=>replace(store,node,offset,length(entry.data.data)-offset,[]).fold(
        fn(changed)=>Ok(tree.Mutation{store:changed.store,node:created.node}),fn(error)=>Err(error)),fn(error)=>Err(errors.Error.Tree(error)));
}
fn split(store:tree.Store,node:u32,offset:u32)->Result<tree.Mutation,errors.Error> {
    return tree.get(store,node).fold(fn(entry)=>split_ready(store,node,entry,offset),fn(error)=>Err(errors.Error.Tree(error)));
}
fn previous(store:tree.Store,node:u32)->Option<u32> {
    return tree.at(store,node).data.parent.fold(fn(parent)=>tree.index_of(tree.at(store,parent).data.children,node).fold(
        fn(index)=>if index==0 {None} else {Some(tree.at(store,parent).data.children.at_or(index-1,0))},fn(unit)=>None),fn(unit)=>None);
}
fn text_step(store:tree.Store,state:TextWalk,backward:Bool)->TextWalk {
    return state.current.fold(fn(node)=>if !tree.valid(store,node) {TextWalk{..state,failure:Some(errors.Error.Tree(tree.Failure.InvalidState))}} else {
        if !text(tree.at(store,node).data.kind) {TextWalk{..state,current:None}} else {
            TextWalk{current:if backward {previous(store,node)} else {tree.next_sibling(store,node)},
                value:if backward {tree.at(store,node).data.data.concat(state.value)} else {state.value.concat(tree.at(store,node).data.data)},failure:None}
        }
    },fn(unit)=>state);
}
fn text_walk(store:tree.Store,current:Option<u32>,value:List<u32>,backward:Bool)->Result<List<u32>,errors.Error> {
    let walked=repeat_until(length(store.nodes),TextWalk{current:current,value:value,failure:None},fn(state)=>state.current==None || state.failure!=None,
        fn(index)=>fn(state)=>text_step(store,state,backward));
    return walked.failure.fold(fn(error)=>Err(error),fn(unit)=>if walked.current==None {Ok(walked.value)} else {Err(errors.Error.Tree(tree.Failure.InvalidState))});
}
fn whole_text(store:tree.Store,node:u32)->Result<List<u32>,errors.Error> {
    return tree.get(store,node).fold(fn(entry)=>if !text(entry.data.kind) {Err(errors.Error.Type)} else {
        text_walk(store,previous(store,node),entry.data.data,true).fold(fn(before)=>text_walk(store,tree.next_sibling(store,node),before,false),fn(error)=>Err(error))
    },fn(error)=>Err(errors.Error.Tree(error)));
}
fn merge_step(state:Run,node:u32)->Run {
    return tree.next_sibling(state.store,node).fold(fn(next)=>if tree.at(state.store,next).data.kind!=3 {Run{..state,done:true}} else {
        append(state.store,node,tree.at(state.store,next).data.data).fold(fn(changed)=>tree.detach(changed.store,next).fold(
            fn(store)=>Run{store:store,done:false,failure:None},fn(error)=>Run{..state,failure:Some(errors.Error.Tree(error))}),
            fn(error)=>Run{..state,failure:Some(error)})
    },fn(unit)=>Run{..state,done:true});
}
fn normalize_text(store:tree.Store,node:u32)->Result<tree.Store,errors.Error> {
    let entry=tree.at(store,node);
    if entry.data.kind!=3 || entry.data.parent==None {return Ok(store);}
    if length(entry.data.data)==0 {return tree.detach(store,node).fold(fn(store)=>Ok(store),fn(error)=>Err(errors.Error.Tree(error)));}
    let merged=repeat_until(length(store.nodes),Run{store:store,done:false,failure:None},fn(state)=>state.done || state.failure!=None,
        fn(index)=>fn(state)=>merge_step(state,node));
    return merged.failure.fold(fn(error)=>Err(error),fn(unit)=>if merged.done {Ok(merged.store)} else {Err(errors.Error.Tree(tree.Failure.InvalidState))});
}
fn normalize_order(store:tree.Store,node:u32,order:List<u32>)->Result<tree.Mutation,errors.Error> {
    let initial:Result<tree.Store,errors.Error>=Ok(store);
    let changed=foldl(order.drop(1),initial,fn(id)=>fn(result)=>result.fold(fn(store)=>normalize_text(store,id),fn(error)=>Err(error)));
    return changed.fold(fn(store)=>Ok(tree.Mutation{store:store,node:node}),fn(error)=>Err(error));
}
fn normalize(store:tree.Store,node:u32)->Result<tree.Mutation,errors.Error> {
    return tree.snapshot(store,node).fold(fn(snapshot)=>data.preorder(snapshot,node).fold(fn(order)=>normalize_order(store,node,order),
        fn(error)=>Err(errors.Error.Tree(tree.Failure.InvalidState))),fn(error)=>Err(errors.Error.Tree(error)));
}
