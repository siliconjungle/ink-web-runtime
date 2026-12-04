module Ink.Web.DOMTree;
import "document.ink" as d;

// Tree-node kernel, independent of JS wrappers and rendering. Allocation takes
// already validated names/data. Attr objects, shadow roots, custom-element
// reactions, live ranges, observers and connection hooks are separate work.
record Entry {
    data:d.Node, document:u32, host:Option<u32>,
    inert_document:Option<u32>, inert:Bool, html:Bool,
}
record Store { nodes:List<Entry>, }
enum Failure { InvalidNode, InvalidState, Hierarchy, NotFound, NotSupported, Capability, }
record Mutation { store:Store, node:u32, }
record OwnerDocument { store:Store, document:u32, }
record Index { index:u32, found:Option<u32>, }
record Ancestors { current:Option<u32>, found:Bool, failed:Bool, }
record Owner { node:u32, document:u32, }
record Reownership { store:Store, pending:List<Owner>, failure:Option<Failure>, }
record Importing { store:Store, index:u32, failure:Option<Failure>, }
record RootWalk { current:u32, done:Bool, failed:Bool, }
record CloneWork { source:u32, document:u32, parent:Option<u32>, }
record Cloning { store:Store, pending:List<CloneWork>, root:Option<u32>, seen:List<u32>, failure:Option<Failure>, }

fn empty()->Store {return Store{nodes:[]};}
fn missing()->Entry {return Entry{data:d.missing_node(),document:0,host:None,inert_document:None,inert:false,html:false};}
fn valid(store:Store,id:u32)->Bool {return id>0 && id<=length(store.nodes);}
fn at(store:Store,id:u32)->Entry {return store.nodes.at_or(if id>0 {id-1} else {4294967295},missing());}
fn get(store:Store,id:u32)->Result<Entry,Failure> {return if valid(store,id) {Ok(at(store,id))} else {Err(Failure.InvalidNode)};}
fn put(store:Store,id:u32,entry:Entry)->Store {return Store{nodes:buffer(store.nodes).set(id-1,entry).freeze()};}
fn put_data(store:Store,id:u32,data:d.Node)->Store {return put(store,id,Entry{..at(store,id),data:data});}
fn allocate(store:Store,entry:Entry)->Result<Mutation,Failure> {
    return if length(store.nodes)>=4294967294 {Err(Failure.Capability)} else {
        Ok(Mutation{store:Store{nodes:store.nodes.concat([entry])},node:length(store.nodes)+1})
    };
}
fn allocate_document(store:Store,html:Bool,inert:Bool)->Result<Mutation,Failure> {
    return allocate(store,Entry{..missing(),document:length(store.nodes)+1,html:html,inert:inert,
        data:d.Node{..d.missing_node(),kind:9,name:[35,100,111,99,117,109,101,110,116],mode:[110,111,45,113,117,105,114,107,115]}});
}
fn template_document(store:Store,id:u32)->Result<OwnerDocument,Failure> {
    if !valid(store,id) || at(store,id).data.kind!=9 {return Err(Failure.InvalidNode);}
    let document=at(store,id);
    if document.inert {return Ok(OwnerDocument{store:store,document:id});}
    return document.inert_document.fold(fn(inert)=>Ok(OwnerDocument{store:store,document:inert}),
        fn(unit)=>allocate_document(store,document.html,true).fold(fn(created)=>
            Ok(OwnerDocument{store:put(created.store,id,Entry{..document,inert_document:Some(created.node)}),document:created.node}),fn(error)=>Err(error)));
}
fn is_template(data:d.Node)->Bool {
    return data.kind==1 && data.name==[116,101,109,112,108,97,116,101] &&
        data.namespace==[104,116,116,112,58,47,47,119,119,119,46,119,51,46,111,114,103,47,49,57,57,57,47,120,104,116,109,108];
}
fn establish_template(created:Mutation)->Result<Mutation,Failure> {
    let element=at(created.store,created.node);
    return template_document(created.store,element.document).fold(fn(owner)=>
        allocate(owner.store,Entry{..missing(),document:owner.document,host:Some(created.node),
            data:d.Node{..d.missing_node(),kind:11,name:[35,100,111,99,117,109,101,110,116,45,102,114,97,103,109,101,110,116]}}).fold(fn(content)=>
                Ok(Mutation{store:put_data(content.store,created.node,d.Node{..element.data,template_content:Some(content.node)}),node:created.node}),fn(error)=>Err(error)),fn(error)=>Err(error));
}
fn allocate_node(store:Store,document:u32,data:d.Node)->Result<Mutation,Failure> {
    if !valid(store,document) || at(store,document).data.kind!=9 {return Err(Failure.InvalidNode);}
    if data.parent!=None || length(data.children)!=0 || data.template_content!=None {return Err(Failure.InvalidState);}
    if data.kind!=1 && data.kind!=3 && data.kind!=4 && data.kind!=7 && data.kind!=8 && data.kind!=10 && data.kind!=11 {return Err(Failure.NotSupported);}
    return allocate(store,Entry{..missing(),data:data,document:document}).fold(fn(created)=>
        if is_template(data) {establish_template(created)} else {Ok(created)},fn(error)=>Err(error));
}
fn owner_document(store:Store,id:u32)->Result<Option<u32>,Failure> {
    return get(store,id).fold(fn(entry)=>Ok(if entry.data.kind==9 {None} else {Some(entry.document)}),fn(error)=>Err(error));
}
fn index_step(children:List<u32>,id:u32,search:Index)->Index {
    return Index{index:search.index+1,found:if children.at_or(search.index,0)==id {Some(search.index)} else {None}};
}
fn index_of(children:List<u32>,id:u32)->Option<u32> {
    return repeat_until(length(children),Index{index:0,found:None},fn(search)=>search.found!=None,
        fn(index)=>fn(search)=>index_step(children,id,search)).found;
}
fn next_sibling(store:Store,id:u32)->Option<u32> {
    return at(store,id).data.parent.fold(fn(parent)=>index_of(at(store,parent).data.children,id).fold(fn(index)=>
        if index+1<length(at(store,parent).data.children) {Some(at(store,parent).data.children.at_or(index+1,0))} else {None},fn(unit)=>None),fn(unit)=>None);
}
fn ancestor_step(store:Store,ancestor:u32,state:Ancestors)->Ancestors {
    return state.current.fold(fn(id)=>if !valid(store,id) {Ancestors{..state,failed:true}} else {
        Ancestors{current:at(store,id).data.parent.fold(fn(parent)=>Some(parent),fn(unit)=>at(store,id).host),found:id==ancestor,failed:false}
    },fn(unit)=>state);
}
fn host_including_ancestor(store:Store,ancestor:u32,node:u32)->Result<Bool,Failure> {
    let result=repeat_until(length(store.nodes),Ancestors{current:Some(node),found:false,failed:false},
        fn(state)=>state.found || state.failed || state.current==None,fn(index)=>fn(state)=>ancestor_step(store,ancestor,state));
    return if result.failed || (!result.found && result.current!=None) {Err(Failure.InvalidState)} else {Ok(result.found)};
}
fn remove_at(store:Store,id:u32,parent:u32,index:u32)->Store {
    let children=at(store,parent).data.children;
    let changed=put_data(store,parent,d.Node{..at(store,parent).data,children:children.take(index).concat(children.drop(index+1))});
    return put_data(changed,id,d.Node{..at(changed,id).data,parent:None});
}
fn detach(store:Store,id:u32)->Result<Store,Failure> {
    return get(store,id).fold(fn(entry)=>entry.data.parent.fold(fn(parent)=>
        if !valid(store,parent) || parent==id {Err(Failure.InvalidState)} else {
            index_of(at(store,parent).data.children,id).fold(fn(index)=>Ok(remove_at(store,id,parent,index)),fn(unit)=>Err(Failure.InvalidState))
        },fn(unit)=>Ok(store)),fn(error)=>Err(error));
}
fn reown_ready(state:Reownership,work:Owner,document:OwnerDocument)->Reownership {
    let entry=at(document.store,work.node);
    let store=put(document.store,work.node,Entry{..entry,document:work.document});
    let children=entry.data.children.map(fn(id)=>Owner{node:id,document:work.document});
    let contents=entry.data.template_content.fold(fn(id)=>if at(store,id).document!=document.document {
        [Owner{node:id,document:document.document}]
    } else {[]},fn(unit)=>[]);
    return Reownership{store:store,pending:contents.concat(children).concat(state.pending.drop(1)),failure:None};
}
fn reown_step(state:Reownership)->Reownership {
    let work=state.pending.at_or(0,Owner{node:0,document:0});
    if !valid(state.store,work.node) || !valid(state.store,work.document) || at(state.store,work.document).data.kind!=9 {
        return Reownership{..state,failure:Some(Failure.InvalidState)};
    }
    if at(state.store,work.node).data.template_content!=None {
        return template_document(state.store,work.document).fold(fn(document)=>reown_ready(state,work,document),
            fn(error)=>Reownership{..state,failure:Some(error)});
    }
    return reown_ready(state,work,OwnerDocument{store:state.store,document:work.document});
}
fn reown(store:Store,node:u32,document:u32)->Result<Store,Failure> {
    let result=repeat_until(length(store.nodes),Reownership{store:store,pending:[Owner{node:node,document:document}],failure:None},
        fn(state)=>state.failure!=None || length(state.pending)==0,fn(index)=>fn(state)=>reown_step(state));
    return result.failure.fold(fn(error)=>Err(error),fn(unit)=>if length(result.pending)==0 {Ok(result.store)} else {Err(Failure.InvalidState)});
}
fn adopt(store:Store,node:u32,document:u32)->Result<Store,Failure> {
    return detach(store,node).fold(fn(detached)=>if at(detached,node).document==document {Ok(detached)} else {reown(detached,node,document)},fn(error)=>Err(error));
}
fn adopt_node(store:Store,document:u32,node:u32)->Result<Mutation,Failure> {
    if !valid(store,document) || !valid(store,node) || at(store,document).data.kind!=9 {return Err(Failure.InvalidNode);}
    if at(store,node).data.kind==9 {return Err(Failure.NotSupported);}
    return adopt(store,node,document).fold(fn(changed)=>Ok(Mutation{store:changed,node:node}),fn(error)=>Err(error));
}
fn excluded(ids:List<u32>,id:u32)->Bool {return index_of(ids,id)!=None;}
fn count_kind(store:Store,children:List<u32>,kind:u32,exclude:List<u32>)->u32 {
    return foldl(children,0,fn(id)=>fn(count)=>count+if !excluded(exclude,id) && at(store,id).data.kind==kind {1} else {0});
}
fn document_validity(store:Store,parent:u32,node:u32,child:Option<u32>,exclude:List<u32>)->Result<Bool,Failure> {
    let kind=at(store,node).data.kind;
    if kind==3 || kind==4 {return Err(Failure.Hierarchy);}
    if kind==7 || kind==8 {return Ok(true);}
    if kind==11 {
        let children=at(store,node).data.children;
        if count_kind(store,children,1,[])>1 || count_kind(store,children,3,[])>0 || count_kind(store,children,4,[])>0 {return Err(Failure.Hierarchy);}
        if count_kind(store,children,1,[])==0 {return Ok(true);}
    }
    let children=at(store,parent).data.children;
    let position=child.fold(fn(id)=>index_of(children,id).fold(fn(index)=>index,fn(unit)=>length(children)),fn(unit)=>length(children));
    if kind==1 || kind==11 {
        return if count_kind(store,children,1,exclude)>0 || child.fold(fn(id)=>
            count_kind(store,children.drop(position+1),10,[])>0 || at(store,id).data.kind==10 && !excluded(exclude,id),fn(unit)=>false) {
            Err(Failure.Hierarchy)
        } else {Ok(true)};
    }
    return if count_kind(store,children,10,exclude)>0 || child.fold(fn(id)=>count_kind(store,children.take(position),1,[])>0,
        fn(unit)=>count_kind(store,children,1,exclude)>0) {Err(Failure.Hierarchy)} else {Ok(true)};
}
fn validity_after_ancestor(store:Store,parent:u32,node:u32,child:Option<u32>,exclude:List<u32>)->Result<Bool,Failure> {
    if child.fold(fn(id)=>!valid(store,id) || at(store,id).data.parent!=Some(parent),fn(unit)=>false) {return Err(Failure.NotFound);}
    let kind=at(store,node).data.kind;
    if kind!=1 && kind!=3 && kind!=4 && kind!=7 && kind!=8 && kind!=10 && kind!=11 {return Err(Failure.Hierarchy);}
    if at(store,parent).data.kind!=9 {return if kind==10 {Err(Failure.Hierarchy)} else {Ok(true)};}
    return document_validity(store,parent,node,child,exclude);
}
fn ensure_validity(store:Store,parent:u32,node:u32,child:Option<u32>,exclude:List<u32>)->Result<Bool,Failure> {
    if !valid(store,parent) || !valid(store,node) {return Err(Failure.InvalidNode);}
    let kind=at(store,parent).data.kind;
    if kind!=1 && kind!=9 && kind!=11 {return Err(Failure.Hierarchy);}
    return host_including_ancestor(store,node,parent).fold(fn(ancestor)=>if ancestor {Err(Failure.Hierarchy)} else {
        validity_after_ancestor(store,parent,node,child,exclude)
    },fn(error)=>Err(error));
}
fn detach_many(store:Store,ids:List<u32>)->Result<Store,Failure> {
    return foldl(ids,Ok(store),fn(id)=>fn(result)=>result.fold(fn(current)=>detach(current,id),fn(error)=>Err(error)));
}
fn attach_ready(store:Store,parent:u32,node:u32,child:Option<u32>)->Result<Store,Failure> {
    let children=at(store,parent).data.children;
    let position=child.fold(fn(id)=>index_of(children,id),fn(unit)=>Some(length(children)));
    return position.fold(fn(index)=>attach_at(store,parent,node,children,index),fn(unit)=>Err(Failure.InvalidState));
}
fn attach_at(store:Store,parent:u32,node:u32,children:List<u32>,index:u32)->Result<Store,Failure> {
    let changed=put_data(store,parent,d.Node{..at(store,parent).data,children:children.take(index).concat([node]).concat(children.drop(index))});
    return Ok(put_data(changed,node,d.Node{..at(changed,node).data,parent:Some(parent)}));
}
fn attach(store:Store,parent:u32,node:u32,child:Option<u32>)->Result<Store,Failure> {
    return adopt(store,node,at(store,parent).document).fold(fn(changed)=>attach_ready(changed,parent,node,child),fn(error)=>Err(error));
}
fn insert(store:Store,parent:u32,node:u32,child:Option<u32>)->Result<Store,Failure> {
    let fragment=at(store,node).data.kind==11;
    let ids=if fragment {at(store,node).data.children} else {[node]};
    // An empty fragment does not get adopted. Nonempty fragment insertion
    // adopts its children individually; its own document remains unchanged.
    return (if fragment {detach_many(store,ids)} else {Ok(store)}).fold(fn(detached)=>
        foldl(ids,Ok(detached),fn(id)=>fn(result)=>result.fold(fn(current)=>attach(current,parent,id,child),fn(error)=>Err(error))),fn(error)=>Err(error));
}
fn pre_insert(store:Store,parent:u32,node:u32,child:Option<u32>)->Result<Mutation,Failure> {
    return ensure_validity(store,parent,node,child,[]).fold(fn(valid)=>pre_insert_valid(store,parent,node,child),fn(error)=>Err(error));
}
fn pre_insert_valid(store:Store,parent:u32,node:u32,child:Option<u32>)->Result<Mutation,Failure> {
    let reference=if child==Some(node) {next_sibling(store,node)} else {child};
    return insert(store,parent,node,reference).fold(fn(changed)=>Ok(Mutation{store:changed,node:node}),fn(error)=>Err(error));
}
fn remove_child(store:Store,parent:u32,node:u32)->Result<Mutation,Failure> {
    if !valid(store,parent) || !valid(store,node) {return Err(Failure.InvalidNode);}
    if at(store,node).data.parent!=Some(parent) {return Err(Failure.NotFound);}
    return detach(store,node).fold(fn(changed)=>Ok(Mutation{store:changed,node:node}),fn(error)=>Err(error));
}
fn replace_ready(store:Store,parent:u32,node:u32,child:u32,reference:Option<u32>)->Result<Mutation,Failure> {
    let detached=if at(store,child).data.parent!=None {detach(store,child)} else {Ok(store)};
    return detached.fold(fn(changed)=>insert(changed,parent,node,reference).fold(fn(result)=>Ok(Mutation{store:result,node:child}),fn(error)=>Err(error)),fn(error)=>Err(error));
}
fn replace_child(store:Store,parent:u32,node:u32,child:u32)->Result<Mutation,Failure> {
    return ensure_validity(store,parent,node,Some(child),[child]).fold(fn(valid)=>replace_valid(store,parent,node,child),fn(error)=>Err(error));
}
fn replace_valid(store:Store,parent:u32,node:u32,child:u32)->Result<Mutation,Failure> {
    let after=next_sibling(store,child);
    let reference=if after==Some(node) {next_sibling(store,node)} else {after};
    return adopt(store,node,at(store,parent).document).fold(fn(changed)=>replace_ready(changed,parent,node,child,reference),fn(error)=>Err(error));
}
fn replace_children(store:Store,parent:u32,node:Option<u32>)->Result<Mutation,Failure> {
    if !valid(store,parent) {return Err(Failure.InvalidNode);}
    let kind=at(store,parent).data.kind;
    if kind!=1 && kind!=9 && kind!=11 {return Err(Failure.Hierarchy);}
    let checked=node.fold(fn(id)=>ensure_validity(store,parent,id,None,at(store,parent).data.children),fn(unit)=>Ok(true));
    return checked.fold(fn(valid)=>detach_many(store,at(store,parent).data.children).fold(fn(detached)=>
        node.fold(fn(id)=>insert(detached,parent,id,None),fn(unit)=>Ok(detached)).fold(fn(changed)=>Ok(Mutation{store:changed,node:parent}),fn(error)=>Err(error)),fn(error)=>Err(error)),fn(error)=>Err(error));
}
fn clone_single(store:Store,node:u32,document:u32)->Result<Mutation,Failure> {
    let entry=at(store,node);
    let data=d.Node{..entry.data,parent:None,children:[],template_content:None};
    if data.kind==9 {
        // This is a newly cloned document, not one created by the template
        // contents-owner algorithm. Its inert-owner cache starts empty.
        return allocate_document(store,entry.html,false).fold(fn(copy)=>
            Ok(Mutation{store:put_data(copy.store,copy.node,data),node:copy.node}),fn(error)=>Err(error));
    }
    return allocate_node(store,document,data);
}
fn clone_content_work(store:Store,source:u32,copy:u32)->List<CloneWork> {
    return at(store,source).data.template_content.fold(fn(content)=>
        at(store,copy).data.template_content.fold(fn(target)=>at(store,content).data.children.map(fn(child)=>
            CloneWork{source:child,document:at(store,target).document,parent:Some(target)}),fn(unit)=>[]),fn(unit)=>[]);
}
fn clone_ready(state:Cloning,work:CloneWork,copy:Mutation,subtree:Bool)->Cloning {
    let document=if at(copy.store,copy.node).data.kind==9 {copy.node} else {work.document};
    let contents=if subtree {clone_content_work(copy.store,work.source,copy.node)} else {[]};
    let children=if subtree {at(copy.store,work.source).data.children.map(fn(child)=>
        CloneWork{source:child,document:document,parent:Some(copy.node)})} else {[]};
    let attached=work.parent.fold(fn(parent)=>attach(copy.store,parent,copy.node,None),fn(unit)=>Ok(copy.store));
    return attached.fold(fn(store)=>Cloning{store:store,pending:contents.concat(children).concat(state.pending.drop(1)),
        root:state.root.fold(fn(root)=>Some(root),fn(unit)=>Some(copy.node)),seen:state.seen.concat([work.source]),failure:None},
        fn(error)=>Cloning{..state,failure:Some(error)});
}
fn clone_step(state:Cloning,subtree:Bool,source_count:u32)->Cloning {
    let work=state.pending.at_or(0,CloneWork{source:0,document:0,parent:None});
    if work.source==0 || work.source>source_count || excluded(state.seen,work.source) ||
        !valid(state.store,work.document) || at(state.store,work.document).data.kind!=9 {
        return Cloning{..state,failure:Some(Failure.InvalidState)};
    }
    return clone_single(state.store,work.source,work.document).fold(fn(copy)=>clone_ready(state,work,copy,subtree),
        fn(error)=>Cloning{..state,failure:Some(error)});
}
fn clone_into(store:Store,node:u32,document:u32,subtree:Bool)->Result<Mutation,Failure> {
    if !valid(store,node) || !valid(store,document) || at(store,document).data.kind!=9 {return Err(Failure.InvalidNode);}
    if at(store,node).data.kind==9 && node!=document {return Err(Failure.NotSupported);}
    // Only the finite source arena is traversed. Cloned nodes never become
    // new source work; malformed cycles/aliases return an explicit error.
    let count=length(store.nodes);
    let result=repeat_until(count,Cloning{store:store,pending:[CloneWork{source:node,document:document,parent:None}],root:None,seen:[],failure:None},
        fn(state)=>state.failure!=None || length(state.pending)==0,fn(index)=>fn(state)=>clone_step(state,subtree,count));
    return result.failure.fold(fn(error)=>Err(error),fn(unit)=>if length(result.pending)!=0 {Err(Failure.InvalidState)} else {
        result.root.fold(fn(root)=>Ok(Mutation{store:result.store,node:root}),fn(unit)=>Err(Failure.InvalidState))
    });
}
fn clone_node(store:Store,node:u32,subtree:Bool)->Result<Mutation,Failure> {
    return get(store,node).fold(fn(entry)=>clone_into(store,node,entry.document,subtree),fn(error)=>Err(error));
}
fn import_node(store:Store,document:u32,node:u32,subtree:Bool)->Result<Mutation,Failure> {
    if !valid(store,document) || !valid(store,node) || at(store,document).data.kind!=9 {return Err(Failure.InvalidNode);}
    if at(store,node).data.kind==9 {return Err(Failure.NotSupported);}
    // Boolean subtree form. Dictionary options/custom-element registries,
    // Attr nodes, shadow roots and element-specific state hooks are not yet
    // represented by this kernel. Existing attribute value records are copied.
    return clone_into(store,node,document,subtree);
}
fn snapshot(store:Store,root:u32)->Result<d.Document,Failure> {
    return if valid(store,root) {Ok(d.Document{root:root,nodes:store.nodes.map(fn(entry)=>entry.data)})} else {Err(Failure.InvalidNode)};
}
fn shift(id:Option<u32>,offset:u32)->Option<u32> {return id.fold(fn(value)=>Some(value+offset),fn(unit)=>None);}
fn shifted(data:d.Node,offset:u32)->d.Node {
    return d.Node{..data,parent:shift(data.parent,offset),children:data.children.map(fn(id)=>id+offset),template_content:shift(data.template_content,offset)};
}
fn source_id(id:u32,count:u32)->Bool {return id>0 && id<=count;}
fn source_links(data:d.Node,count:u32)->Bool {
    return data.parent.fold(fn(id)=>source_id(id,count),fn(unit)=>true) &&
        data.template_content.fold(fn(id)=>source_id(id,count),fn(unit)=>true) &&
        foldl(data.children,true,fn(id)=>fn(valid)=>valid && source_id(id,count));
}
fn import_link(state:Importing,offset:u32,count:u32)->Importing {
    let id=state.index+offset+1;let entry=at(state.store,id);
    let source=d.Node{..entry.data,parent:entry.data.parent.fold(fn(parent)=>Some(parent-offset),fn(unit)=>None),
        children:entry.data.children.map(fn(child)=>child-offset),template_content:entry.data.template_content.fold(fn(content)=>Some(content-offset),fn(unit)=>None)};
    if !source_links(source,count) {return Importing{..state,failure:Some(Failure.InvalidState)};}
    return entry.data.template_content.fold(fn(content)=>if at(state.store,content).data.kind!=11 || at(state.store,content).host!=None {
        Importing{..state,failure:Some(Failure.InvalidState)}
    } else {Importing{store:put(state.store,content,Entry{..at(state.store,content),host:Some(id)}),index:state.index+1,failure:None}},
        fn(unit)=>Importing{..state,index:state.index+1});
}
fn import_table(store:Store,source:d.Document,document:u32,html:Bool)->Result<Mutation,Failure> {
    let offset=length(store.nodes);let count=length(source.nodes);
    if count>4294967294-offset {return Err(Failure.Capability);}
    let nodes=source.nodes.map(fn(data)=>Entry{..missing(),data:shifted(data,offset),document:document,html:data.kind==9 && html});
    let appended=Store{nodes:store.nodes.concat(nodes)};
    let linked=repeat_until(count,Importing{store:appended,index:0,failure:None},fn(state)=>state.failure!=None,
        fn(index)=>fn(state)=>import_link(state,offset,count));
    return linked.failure.fold(fn(error)=>Err(error),fn(unit)=>
        reown(linked.store,source.root+offset,document).fold(fn(owned)=>Ok(Mutation{store:owned,node:source.root+offset}),fn(error)=>Err(error)));
}
fn import_fragment(store:Store,source:d.Document,document:u32)->Result<Mutation,Failure> {
    if !valid(store,document) || at(store,document).data.kind!=9 || source.root==0 || source.root>length(source.nodes) {return Err(Failure.InvalidNode);}
    if source.nodes.at_or(source.root-1,d.missing_node()).kind!=11 {return Err(Failure.InvalidState);}
    return import_table(store,source,document,at(store,document).html);
}
fn import_document(store:Store,source:d.Document,html:Bool)->Result<Mutation,Failure> {
    // Source is the validated captured document table produced by the HTML
    // raiser. This is not a validator for arbitrary user-constructed graphs.
    if source.root==0 || source.root>length(source.nodes) {return Err(Failure.InvalidNode);}
    let root=source.nodes.at_or(source.root-1,d.missing_node());
    if root.parent!=None {return Err(Failure.InvalidState);}
    if root.kind==9 {return import_table(store,source,length(store.nodes)+source.root,html);}
    if root.kind!=11 {return Err(Failure.InvalidState);}
    return allocate_document(store,html,false).fold(fn(created)=>import_fragment(created.store,source,created.node),fn(error)=>Err(error));
}
fn root_step(store:Store,state:RootWalk)->RootWalk {
    return if !valid(store,state.current) {RootWalk{..state,failed:true}} else {
        at(store,state.current).data.parent.fold(fn(parent)=>RootWalk{current:parent,done:false,failed:false},fn(unit)=>RootWalk{..state,done:true})
    };
}
fn root_node(store:Store,id:u32)->Result<u32,Failure> {
    let result=repeat_until(length(store.nodes),RootWalk{current:id,done:false,failed:false},fn(state)=>state.done || state.failed,
        fn(index)=>fn(state)=>root_step(store,state));
    return if result.done {Ok(result.current)} else {Err(Failure.InvalidState)};
}
fn is_connected(store:Store,id:u32)->Result<Bool,Failure> {
    // Template hosts do not turn their inert content tree into a connected
    // tree. Shadow-including connectivity is part of future shadow-root work.
    return root_node(store,id).fold(fn(root)=>Ok(at(store,root).data.kind==9),fn(error)=>Err(error));
}
fn node_name(store:Store,id:u32)->Result<List<u32>,Failure> {
    return get(store,id).fold(fn(entry)=>Ok(if entry.data.kind==1 && is_html_namespace(entry.data.namespace) && at(store,entry.document).html {
        entry.data.name.map(fn(unit)=>if unit>=97 && unit<=122 {unit-32} else {unit})
    } else {entry.data.name}),fn(error)=>Err(error));
}
fn is_html_namespace(namespace:List<u32>)->Bool {
    return namespace==[104,116,116,112,58,47,47,119,119,119,46,119,51,46,111,114,103,47,49,57,57,57,47,120,104,116,109,108];
}
