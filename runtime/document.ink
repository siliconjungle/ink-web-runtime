module Ink.Web.Document;

// Ordinary parsed-document data. This is the shared representation for HTML
// raising and future DOM/layout code; target lowerings need no HTML knowledge.
// Node identities are stable one-based arena positions. Template content is a
// separate fragment, not an element child. Browser wrappers, mutation, owner
// documents, events, script execution and rendering are not supplied here.
record Attribute {
    namespace:Option<List<u32>>, prefix:Option<List<u32>>,
    name:List<u32>, value:List<u32>,
}
record Node {
    kind:u32, name:List<u32>, namespace:List<u32>, data:List<u32>,
    public_id:List<u32>, system_id:List<u32>, mode:List<u32>,
    attributes:List<Attribute>, parent:Option<u32>, children:List<u32>,
    template_content:Option<u32>,
}
record Document { root:u32, nodes:List<Node>, }
enum Error { InvalidNode, InvalidTree, }
record Walk { pending:List<u32>, order:List<u32>, failed:Bool, }
record AttributeSearch { index:u32, found:Option<List<u32>>, }

fn missing_node()->Node {
    return Node{kind:0,name:[],namespace:[],data:[],public_id:[],system_id:[],mode:[],
        attributes:[],parent:None,children:[],template_content:None};
}
fn missing_attribute()->Attribute {
    return Attribute{namespace:None,prefix:None,name:[],value:[]};
}
fn node(document:Document,id:u32)->Result<Node,Error> {
    return if id==0 || id>length(document.nodes) {Err(Error.InvalidNode)} else {Ok(document.nodes.at_or(id-1,missing_node()))};
}
fn attribute_step(attributes:List<Attribute>,namespace:Option<List<u32>>,name:List<u32>,search:AttributeSearch)->AttributeSearch {
    let current=attributes.at_or(search.index,missing_attribute());
    return AttributeSearch{index:search.index+1,found:if current.namespace==namespace && current.name==name {Some(current.value)} else {None}};
}
fn attribute(document:Document,id:u32,namespace:Option<List<u32>>,name:List<u32>)->Result<Option<List<u32>>,Error> {
    return node(document,id).fold(fn(current)=>Ok(repeat_until(length(current.attributes),AttributeSearch{index:0,found:None},
        fn(search)=>search.found!=None,fn(index)=>fn(search)=>attribute_step(current.attributes,namespace,name,search)).found),fn(error)=>Err(error));
}
fn walk_node(document:Document,walk:Walk,id:u32,current:Node)->Walk {
    return Walk{pending:current.children.concat(walk.pending.drop(1)),order:walk.order.concat([id]),failed:false};
}
fn walk_step(document:Document,walk:Walk)->Walk {
    let id=walk.pending.at_or(0,0);
    return node(document,id).fold(fn(current)=>walk_node(document,walk,id,current),
        fn(error)=>Walk{..walk,failed:true});
}
fn preorder(document:Document,root:u32)->Result<List<u32>,Error> {
    // The finite arena is the maximum size of a well-formed subtree. A malformed
    // cycle cannot cause unbounded evaluation. The raiser constructs trees;
    // public record construction is not an untrusted-tree validation boundary.
    let walked=repeat_until(length(document.nodes),Walk{pending:[root],order:[],failed:false},
        fn(walk)=>walk.failed || length(walk.pending)==0,fn(index)=>fn(walk)=>walk_step(document,walk));
    return if walked.failed || length(walked.pending)!=0 {Err(Error.InvalidTree)} else {Ok(walked.order)};
}
fn text_piece(document:Document,id:u32)->List<u32> {
    return node(document,id).fold(fn(current)=>if current.kind==3 || current.kind==4 {current.data} else {[]},fn(error)=>[]);
}
fn descendant_text(document:Document,root:u32)->Result<List<u32>,Error> {
    return preorder(document,root).fold(fn(order)=>Ok(foldl(order,[],fn(id)=>fn(text)=>text.concat(text_piece(document,id)))),fn(error)=>Err(error));
}
fn node_text(document:Document,id:u32,current:Node)->Result<Option<List<u32>>,Error> {
    if current.kind==3 || current.kind==4 || current.kind==7 || current.kind==8 {return Ok(Some(current.data));}
    if current.kind==1 || current.kind==11 {return descendant_text(document,id).fold(fn(text)=>Ok(Some(text)),fn(error)=>Err(error));}
    return Ok(None);
}
fn text_content(document:Document,id:u32)->Result<Option<List<u32>>,Error> {
    return node(document,id).fold(fn(current)=>node_text(document,id,current),fn(error)=>Err(error));
}
fn element_id_matches(current:Node,key:List<u32>)->Bool {
    if current.kind!=1 || length(key)==0 {return false;}
    let found=repeat_until(length(current.attributes),AttributeSearch{index:0,found:None},fn(search)=>search.found!=None,
        fn(index)=>fn(search)=>attribute_step(current.attributes,None,[105,100],search)).found;
    return found==Some(key);
}
fn element_by_id(document:Document,root:u32,key:List<u32>)->Result<Option<u32>,Error> {
    return preorder(document,root).fold(fn(order)=>Ok(foldl(order,None,fn(id)=>fn(found)=>
        if found!=None {found} else {node(document,id).fold(fn(current)=>if element_id_matches(current,key) {Some(id)} else {None},fn(error)=>None)})),fn(error)=>Err(error));
}
fn expanded_name_matches(current:Node,namespace:Option<List<u32>>,name:Option<List<u32>>)->Bool {
    return current.kind==1 && namespace.fold(fn(value)=>value==current.namespace,fn(unit)=>true) && name.fold(fn(value)=>value==current.name,fn(unit)=>true);
}
fn elements_named(document:Document,root:u32,namespace:Option<List<u32>>,name:Option<List<u32>>)->Result<List<u32>,Error> {
    // A precise expanded-name query kernel, not the browser's HTML-case-folding
    // getElementsByTagName wrapper or a live HTMLCollection implementation.
    return preorder(document,root).fold(fn(order)=>Ok(foldl(order,[],fn(id)=>fn(found)=>
        node(document,id).fold(fn(current)=>if expanded_name_matches(current,namespace,name) {found.concat([id])} else {found},fn(error)=>found))),fn(error)=>Err(error));
}
