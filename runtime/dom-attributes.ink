module Ink.Web.DOMAttributes;
import "document.ink" as data;
import "dom-tree.ink" as tree;
import "dom-error.ink" as errors;
import "dom-names.ink" as names;

// Attribute value records on owned elements. Attr identity/NamedNodeMap,
// Trusted Types, custom-element reactions and attribute-change hooks remain
// separate requirements. This module does not stand in for those capabilities.
record Search { index:u32, found:Option<u32>, }
record Toggle { store:tree.Store, present:Bool, }
fn element(store:tree.Store,node:u32)->Result<tree.Entry,errors.Error> {
    return tree.get(store,node).fold(fn(entry)=>if entry.data.kind==1 {Ok(entry)} else {Err(errors.Error.Type)},fn(error)=>Err(errors.Error.Tree(error)));
}
fn qualified(attribute:data.Attribute)->List<u32> {
    return attribute.prefix.fold(fn(prefix)=>prefix.concat([58]).concat(attribute.name),fn(unit)=>attribute.name);
}
fn key(store:tree.Store,entry:tree.Entry,name:List<u32>)->List<u32> {
    return if tree.is_html_namespace(entry.data.namespace) && tree.at(store,entry.document).html {names.lowercase(name)} else {name};
}
fn search_step(attributes:List<data.Attribute>,name:List<u32>,ns:Option<List<u32>>,by_name:Bool,state:Search)->Search {
    let attribute=attributes.at_or(state.index,data.missing_attribute());
    let matches=if by_name {qualified(attribute)==name} else {attribute.namespace==ns && attribute.name==name};
    return Search{index:state.index+1,found:if matches {Some(state.index)} else {None}};
}
fn search(attributes:List<data.Attribute>,name:List<u32>,ns:Option<List<u32>>,by_name:Bool)->Option<u32> {
    return repeat_until(length(attributes),Search{index:0,found:None},fn(state)=>state.found!=None,
        fn(index)=>fn(state)=>search_step(attributes,name,ns,by_name,state)).found;
}
fn value(entry:tree.Entry,index:Option<u32>)->Option<List<u32>> {
    return index.fold(fn(index)=>Some(entry.data.attributes.at_or(index,data.missing_attribute()).value),fn(unit)=>None);
}
fn get(store:tree.Store,node:u32,name:List<u32>)->Result<Option<List<u32>>,errors.Error> {
    return element(store,node).fold(fn(entry)=>Ok(value(entry,search(entry.data.attributes,key(store,entry,name),None,true))),fn(error)=>Err(error));
}
fn get_ns(store:tree.Store,node:u32,ns:Option<List<u32>>,local:List<u32>)->Result<Option<List<u32>>,errors.Error> {
    return element(store,node).fold(fn(entry)=>Ok(value(entry,search(entry.data.attributes,local,names.namespace(ns),false))),fn(error)=>Err(error));
}
fn write(store:tree.Store,node:u32,entry:tree.Entry,index:Option<u32>,attribute:data.Attribute)->tree.Mutation {
    // Updating an existing expanded name preserves its existing prefix/order.
    let attributes=index.fold(fn(index)=>buffer(entry.data.attributes).set(index,data.Attribute{..entry.data.attributes.at_or(index,data.missing_attribute()),value:attribute.value}).freeze(),
        fn(unit)=>entry.data.attributes.concat([attribute]));
    return tree.Mutation{store:tree.put_data(store,node,data.Node{..entry.data,attributes:attributes}),node:node};
}
fn set(store:tree.Store,node:u32,name:List<u32>,value:List<u32>)->Result<tree.Mutation,errors.Error> {
    return element(store,node).fold(fn(entry)=>set_ready(store,node,entry,name,value),fn(error)=>Err(error));
}
fn set_ready(store:tree.Store,node:u32,entry:tree.Entry,name:List<u32>,value:List<u32>)->Result<tree.Mutation,errors.Error> {
    if !names.valid_name(name,true) {return Err(errors.Error.InvalidCharacter);}
    let local=key(store,entry,name);
    return Ok(write(store,node,entry,search(entry.data.attributes,local,None,true),data.Attribute{namespace:None,prefix:None,name:local,value:value}));
}
fn set_ns(store:tree.Store,node:u32,ns:Option<List<u32>>,name:List<u32>,value:List<u32>)->Result<tree.Mutation,errors.Error> {
    return element(store,node).fold(fn(entry)=>names.extract(ns,name).fold(fn(extracted)=>
        Ok(write(store,node,entry,search(entry.data.attributes,extracted.local,extracted.namespace,false),
            data.Attribute{namespace:extracted.namespace,prefix:extracted.prefix,name:extracted.local,value:value})),fn(error)=>Err(error)),fn(error)=>Err(error));
}
fn remove_at(store:tree.Store,node:u32,entry:tree.Entry,index:Option<u32>)->tree.Mutation {
    let attributes=index.fold(fn(index)=>entry.data.attributes.take(index).concat(entry.data.attributes.drop(index+1)),fn(unit)=>entry.data.attributes);
    return tree.Mutation{store:tree.put_data(store,node,data.Node{..entry.data,attributes:attributes}),node:node};
}
fn remove(store:tree.Store,node:u32,name:List<u32>)->Result<tree.Mutation,errors.Error> {
    return element(store,node).fold(fn(entry)=>Ok(remove_at(store,node,entry,search(entry.data.attributes,key(store,entry,name),None,true))),fn(error)=>Err(error));
}
fn remove_ns(store:tree.Store,node:u32,ns:Option<List<u32>>,local:List<u32>)->Result<tree.Mutation,errors.Error> {
    return element(store,node).fold(fn(entry)=>Ok(remove_at(store,node,entry,search(entry.data.attributes,local,names.namespace(ns),false))),fn(error)=>Err(error));
}
fn toggle(store:tree.Store,node:u32,name:List<u32>,force:Option<Bool>)->Result<Toggle,errors.Error> {
    return element(store,node).fold(fn(entry)=>toggle_ready(store,node,entry,name,force),fn(error)=>Err(error));
}
fn toggle_ready(store:tree.Store,node:u32,entry:tree.Entry,name:List<u32>,force:Option<Bool>)->Result<Toggle,errors.Error> {
    if !names.valid_name(name,true) {return Err(errors.Error.InvalidCharacter);}
    let local=key(store,entry,name);let index=search(entry.data.attributes,local,None,true);
    let present=force.fold(fn(value)=>value,fn(unit)=>index==None);
    let changed=if present && index==None {write(store,node,entry,None,data.Attribute{namespace:None,prefix:None,name:local,value:[]})} else {
        if !present && index!=None {remove_at(store,node,entry,index)} else {tree.Mutation{store:store,node:node}}
    };
    return Ok(Toggle{store:changed.store,present:present});
}
fn attribute_names(store:tree.Store,node:u32)->Result<List<List<u32>>,errors.Error> {
    return element(store,node).fold(fn(entry)=>Ok(entry.data.attributes.map(fn(attribute)=>qualified(attribute))),fn(error)=>Err(error));
}
