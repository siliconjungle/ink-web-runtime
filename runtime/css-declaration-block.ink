module Ink.Web.CSSDeclarationBlock;
import "css-components.ink" as components;

// Ordinary CSSOM declaration state. Property grammars provide canonical names,
// longhand expansion, canonical values and logical-group/mapping metadata.
// A pending request is a trusted internal continuation, not a wire protocol.
record Key { name:List<u32>, group:u32, mapping:u32, }
record Property { name:List<u32>, supported:Bool, longhands:List<Key>, }
record Declaration { key:Key, value:List<u32>, important:Bool, }
record Block { declarations:List<Declaration>, readonly:Bool, }
record Limits { declarations:u32, value_units:u32, expanded:u32, }
record Profile { priority_before_empty:Bool, }
record Change { block:Block, updated:Bool, }
record Selection { declarations:List<Declaration>, complete:Bool, important:Bool, }
record Removal { change:Change, previous:Selection, }
record Request { change:Change, property:Property, value:List<u32>, important:Bool, pending:Bool, }
enum Failure { Readonly, InvalidInput, Budget, InvalidExpansion, }

fn default_limits()->Limits {return Limits{declarations:65535,value_units:1048576,expanded:4096};}
fn current_profile()->Profile {return Profile{priority_before_empty:false};}
fn chromium_2026_profile()->Profile {return Profile{priority_before_empty:true};}
fn empty()->Block {return Block{declarations:[],readonly:false};}
fn name(value:List<u32>)->List<u32> {return if components.custom_name(value) {value} else {components.lower(value)};}
fn missing_key()->Key {return Key{name:[],group:0,mapping:0};}
fn missing_declaration()->Declaration {return Declaration{key:missing_key(),value:[],important:false};}
fn index(block:Block,property:List<u32>)->Option<u32> {
    return foldl(components.range(length(block.declarations)),None,fn(index)=>fn(found)=>if block.declarations.at_or(index,missing_declaration()).key.name==property {Some(index)} else {found});
}
fn valid_key(key:Key)->Bool {return length(key.name)>0 && components.units(key.name) && name(key.name)==key.name && (key.group!=0 || key.mapping==0);}
fn valid_limits(limits:Limits)->Bool {return limits.declarations>0 && limits.declarations<=65535 && limits.value_units>0 && limits.value_units<=8388608 && limits.expanded>0 && limits.expanded<=65535;}
fn valid_item(block:Block,index:u32,limits:Limits)->Bool {
    let item=block.declarations.at_or(index,missing_declaration());
    return valid_key(item.key) && components.units(item.value) && length(item.value)<=limits.value_units &&
        !foldl(block.declarations.take(index),false,fn(before)=>fn(found)=>found || before.key.name==item.key.name);
}
fn valid(block:Block,limits:Limits)->Bool {
    return valid_limits(limits) && length(block.declarations)<=limits.declarations && foldl(components.range(length(block.declarations)),true,fn(index)=>fn(ok)=>ok && valid_item(block,index,limits));
}
fn valid_property(property:Property,limits:Limits)->Bool {
    return components.units(property.name) && name(property.name)==property.name && length(property.longhands)<=limits.expanded &&
        (property.supported || length(property.longhands)==0) &&
        (!property.supported || length(property.name)>0 && length(property.longhands)>0) &&
        foldl(components.range(length(property.longhands)),true,fn(index)=>fn(ok)=>ok && valid_property_key(property,index));
}
fn valid_property_key(property:Property,index:u32)->Bool {
    let key=property.longhands.at_or(index,missing_key());
    return valid_key(key) && !foldl(property.longhands.take(index),false,fn(before)=>fn(found)=>found || before.name==key.name);
}
fn item(block:Block,index:u32)->List<u32> {return block.declarations.at_or(index,missing_declaration()).key.name;}
fn select(block:Block,property:Property)->Selection {
    let declarations:List<Declaration>=foldl(property.longhands,[],fn(key)=>fn(result)=>index(block,key.name).fold(fn(index)=>result.concat([block.declarations.at_or(index,missing_declaration())]),fn(unit)=>result));
    let complete=property.supported && length(property.longhands)>0 && length(declarations)==length(property.longhands);
    return Selection{declarations:declarations,complete:complete,important:complete && foldl(declarations,true,fn(item)=>fn(ok)=>ok && item.important)};
}
fn without(block:Block,keys:List<Key>)->Block {
    return Block{..block,declarations:foldl(block.declarations,[],fn(item)=>fn(result)=>if foldl(keys,false,fn(key)=>fn(found)=>found || key.name==item.key.name) {result} else {result.concat([item])})};
}
fn remove_ready(block:Block,property:Property)->Removal {
    let after=without(block,property.longhands);
    return Removal{change:Change{block:after,updated:length(after.declarations)!=length(block.declarations)},previous:select(block,property)};
}
fn remove(block:Block,property:Property,limits:Limits)->Result<Removal,Failure> {
    if block.readonly {return Err(Failure.Readonly);}
    return if valid(block,limits) && valid_property(property,limits) {Ok(remove_ready(block,property))} else {Err(Failure.InvalidInput)};
}
fn logical_conflict(group:u32,mapping:u32,other_group:u32,other_mapping:u32)->Bool {return group!=0 && group==other_group && mapping!=other_mapping;}
fn conflicting(key:Key,other:Key)->Bool {return logical_conflict(key.group,key.mapping,other.group,other.mapping);}
fn replace_existing(block:Block,position:u32,item:Declaration)->Block {
    let moves=foldl(block.declarations.drop(position+1),false,fn(after)=>fn(found)=>found || conflicting(item.key,after.key));
    return if moves {Block{..without(block,[item.key]),declarations:without(block,[item.key]).declarations.concat([item])}} else {Block{..block,declarations:buffer(block.declarations).set(position,item).freeze()}};
}
fn put(block:Block,item:Declaration)->Block {
    return index(block,item.key.name).fold(fn(position)=>replace_existing(block,position,item),fn(unit)=>Block{..block,declarations:block.declarations.concat([item])});
}
fn unrequested(change:Change,property:Property,value:List<u32>,important:Bool)->Request {return Request{change:change,property:property,value:value,important:important,pending:false};}
fn prepare_set(block:Block,property:Property,value:List<u32>,priority:List<u32>,profile:Profile,limits:Limits)->Result<Request,Failure> {
    if block.readonly {return Err(Failure.Readonly);}
    if !valid(block,limits) || !valid_property(property,limits) || !components.units(value) || !components.units(priority) {return Err(Failure.InvalidInput);}
    let unchanged=Change{block:block,updated:false};
    if !property.supported {return Ok(unrequested(unchanged,property,value,false));}
    let important=components.lower(priority)==[105,109,112,111,114,116,97,110,116];
    // Current CSSOM removes before validating priority; Chromium158 does the
    // reverse. Preserve that observed engine difference in an explicit profile.
    if length(value)==0 && !profile.priority_before_empty {return Ok(unrequested(remove_ready(block,property).change,property,value,false));}
    if length(priority)>0 && !important {return Ok(unrequested(unchanged,property,value,false));}
    if length(value)==0 {return Ok(unrequested(remove_ready(block,property).change,property,value,false));}
    if length(value)>limits.value_units {return Err(Failure.Budget);}
    return Ok(Request{change:unchanged,property:property,value:value,important:important,pending:true});
}
fn expanded_item(request:Request,values:List<List<u32>>,index:u32)->Declaration {return Declaration{key:request.property.longhands.at_or(index,missing_key()),value:values.at_or(index,[]),important:request.important};}
fn apply_values(request:Request,values:List<List<u32>>,limits:Limits)->Result<Change,Failure> {
    if length(values)!=length(request.property.longhands) || !foldl(values,true,fn(value)=>fn(ok)=>ok && components.units(value) && length(value)<=limits.value_units) {return Err(Failure.InvalidExpansion);}
    let after=foldl(components.range(length(values)),request.change.block,fn(index)=>fn(block)=>put(block,expanded_item(request,values,index)));
    return if length(after.declarations)>limits.declarations {Err(Failure.Budget)} else {Ok(Change{block:after,updated:after!=request.change.block})};
}
fn resolve_set(request:Request,values:Option<List<List<u32>>>,limits:Limits)->Result<Change,Failure> {
    if !valid_limits(limits) {return Err(Failure.InvalidInput);}
    if !request.pending {return Ok(request.change);}
    return values.fold(fn(values)=>apply_values(request,values,limits),fn(unit)=>Ok(request.change));
}
// A declaration-list parser first expands eligible source declarations. Their
// importance participates in duplicate selection; imperative setProperty does
// not preserve an old important flag against a new normal value.
fn cascade_source(block:Block,item:Declaration)->Block {
    let selected=index(block,item.key.name).fold(fn(index)=>source_winner(block.declarations.at_or(index,missing_declaration()),item),fn(unit)=>item);
    let rest=without(block,[item.key]);
    // Materialize one effective declaration at its last source occurrence.
    // Its selected important value can come from an earlier occurrence.
    return Block{..rest,declarations:rest.declarations.concat([selected])};
}
fn source_winner(before:Declaration,after:Declaration)->Declaration {return if before.important && !after.important {before} else {after};}
fn replace_source(block:Block,declarations:List<Declaration>,limits:Limits)->Result<Change,Failure> {
    if block.readonly {return Err(Failure.Readonly);}
    if !valid(block,limits) || !foldl(declarations,true,fn(item)=>fn(ok)=>ok && valid_key(item.key) && components.units(item.value) && length(item.value)<=limits.value_units) {return Err(Failure.InvalidInput);}
    if length(declarations)>limits.declarations {return Err(Failure.Budget);}
    let after=foldl(declarations,Block{declarations:[],readonly:false},fn(item)=>fn(state)=>cascade_source(state,item));
    // cssText assignment always requests the style-attribute update, even for
    // an equal parsed block. The host must execute that effect separately.
    return Ok(Change{block:after,updated:true});
}
