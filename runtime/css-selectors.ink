module Ink.Web.CSSSelectors;
import "dom-tree.ink" as tree;
import "document.ink" as document;
import "dom-names.ink" as names;
import "text.ink" as text;

// Ordinary finite selector programs, evaluated in dependency order over owned
// DOM data. Earlier rows supply boolean subexpressions/relations; no frontend
// or target lowerer implements matching. Dynamic/pseudo-element/shadow states,
// forgiving-list recovery and the rest of CSS remain separate requirements.
// Namespace:0 any,1 absent,2 exact URI. Attribute flags:0 HTML default,1 i,2 s.
// Ops:1 type/universal,2 ID,3 class,4 attribute,5 root,6 scope,7 nth,
// 8 and,9 or,10 not,11..14 ancestor/parent/previous/preceding,
// 15..18 inverse descendant/child/next/following (relative :has).
record Rule { operation:u32, left:u32, right:u32, name:List<u32>, namespace:u32, uri:List<u32>, value:List<u32>, flags:u32, a:Int, b:Int, }
record Specificity { ids:u32, classes:u32, types:u32, }
record Selector { rule:u32, specificity:Specificity, }
record Program { schema:u32, rules:List<Rule>, selectors:List<Selector>, }
record Results { rows:List<List<Bool>>, }
record Match { matched:Bool, specificity:Specificity, }
enum Failure { InvalidProgram, InvalidNode, InvalidTree, Budget, }
record Walk { current:Option<u32>, found:Bool, }
record Siblings { index:u32, total:u32, position:u32, }
record Powers { value:Int, powers:List<Int>, }
fn zero()->Specificity {return Specificity{ids:0,classes:0,types:0};}
fn range(start:u32,end:u32)->List<u32> {
    return if start>=end {[]} else {repeat_until(end-start,[],fn(values)=>false,fn(index)=>fn(values)=>values.concat([start+index]))};
}
fn missing()->Rule {return Rule{operation:0,left:0,right:0,name:[],namespace:0,uri:[],value:[],flags:0,a:0,b:0};}
fn empty()->Program {return Program{schema:1,rules:[],selectors:[]};}
fn valid_rule(rule:Rule,index:u32)->Bool {
    if !foldl(rule.name.concat(rule.uri).concat(rule.value),true,fn(unit)=>fn(valid)=>valid && unit<=65535) {return false;}
    if rule.operation==1 {return rule.namespace<=2;}
    if rule.operation==2 || rule.operation==3 {return length(rule.name)>0;}
    if rule.operation==5 || rule.operation==6 {return true;}
    if rule.operation==4 {return length(rule.name)>0 && rule.namespace<=2 && rule.flags<=2 && rule.right<=6;}
    if rule.operation==7 {return rule.flags<=3 && (rule.left==4294967295 || rule.left<index) && rule.a>=-2147483647 && rule.a<=2147483647 && rule.b>=-2147483647 && rule.b<=2147483647;}
    if rule.operation==8 || rule.operation==9 || rule.operation>=11 && rule.operation<=14 {return rule.left<index && rule.right<index;}
    return (rule.operation==10 || rule.operation>=15 && rule.operation<=18) && rule.left<index;
}
fn valid(program:Program)->Bool {
    if program.schema!=1 || length(program.rules)==0 || length(program.selectors)==0 {return false;}
    return foldl(range(0,length(program.rules)),true,fn(index)=>fn(valid)=>valid && valid_rule(program.rules.at_or(index,missing()),index)) &&
        foldl(program.selectors,true,fn(selector)=>fn(valid)=>valid && selector.rule<length(program.rules));
}
fn html(store:tree.Store,node:u32)->Bool {let entry=tree.at(store,node);return tree.is_html_namespace(entry.data.namespace) && tree.at(store,entry.document).html;}
fn quirks(store:tree.Store,node:u32)->Bool {return tree.at(store,tree.at(store,node).document).data.mode==text.code_units("quirks");}
fn namespace(rule:Rule,uri:Option<List<u32>>)->Bool {return rule.namespace==0 || if rule.namespace==1 {uri==None} else {uri==Some(rule.uri)};}
fn equal(a:List<u32>,b:List<u32>,insensitive:Bool)->Bool {return if insensitive {names.lowercase(a)==names.lowercase(b)} else {a==b};}
fn contains(value:List<u32>,part:List<u32>)->Bool {
    if length(part)==0 || length(part)>length(value) {return false;}
    return foldl(range(0,length(value)-length(part)+1),false,fn(index)=>fn(found)=>found || value.drop(index).take(length(part))==part);
}
fn word(value:List<u32>,part:List<u32>)->Bool {
    if length(part)==0 || foldl(part,false,fn(unit)=>fn(found)=>found || names.ascii_whitespace(unit)) {return false;}
    let separator:List<u32>=[32];
    let padded=separator.concat(value.map(fn(unit)=>if names.ascii_whitespace(unit) {32} else {unit})).concat([32]);
    return contains(padded,separator.concat(part).concat([32]));
}
fn insensitive_attribute(name:List<u32>)->Bool {
    let attributes=["accept","accept-charset","align","alink","axis","bgcolor","charset","checked","clear","codetype","color","compact","declare","defer","dir","direction","disabled","enctype","face","frame","hreflang","http-equiv","lang","language","link","media","method","multiple","nohref","noresize","noshade","nowrap","readonly","rel","rev","rules","scope","scrolling","selected","shape","target","text","type","valign","valuetype","vlink"];
    return foldl(attributes,false,fn(attribute)=>fn(found)=>found || text.code_units(attribute)==name);
}
fn value_matches(value:List<u32>,part:List<u32>,matcher:u32)->Bool {
    if matcher==0 {return true;}
    if matcher==1 {return value==part;}
    if matcher==2 {return word(value,part);}
    if matcher==3 {return value==part || value.take(length(part)+1)==part.concat([45]);}
    if length(part)==0 {return false;}
    if matcher==4 {return value.take(length(part))==part;}
    if matcher==5 {return length(value)>=length(part) && value.drop(length(value)-length(part))==part;}
    return contains(value,part);
}
fn attribute(store:tree.Store,node:u32,rule:Rule,item:document.Attribute)->Bool {
    // HTML lowers the selector's local name even for namespaced attributes;
    // the stored local name is compared exactly (WHATWG HTML PR2700).
    let fold=html(store,node);
    let name=if fold {names.lowercase(rule.name)} else {rule.name};
    if item.name!=name || !namespace(rule,item.namespace) {return false;}
    let insensitive=rule.flags==1 || rule.flags==0 && fold && insensitive_attribute(item.name);
    return value_matches(if insensitive {names.lowercase(item.value)} else {item.value},if insensitive {names.lowercase(rule.value)} else {rule.value},rule.right);
}
fn identity(store:tree.Store,node:u32,rule:Rule)->Bool {
    let key=if rule.operation==2 {text.code_units("id")} else {text.code_units("class")};
    return foldl(tree.at(store,node).data.attributes,false,fn(item)=>fn(found)=>found || item.namespace==None && item.name==key &&
        if rule.operation==2 {equal(item.value,rule.name,quirks(store,node))} else {
            word(if quirks(store,node) {names.lowercase(item.value)} else {item.value},if quirks(store,node) {names.lowercase(rule.name)} else {rule.name})
        });
}
fn cell(table:Results,row:u32,node:u32)->Bool {return node>0 && table.rows.at_or(row,[]).at_or(node-1,false);}
fn previous(store:tree.Store,node:u32)->Option<u32> {
    return tree.at(store,node).data.parent.fold(fn(parent)=>tree.index_of(tree.at(store,parent).data.children,node).fold(fn(index)=>
        foldl(tree.at(store,parent).data.children.take(index),None,fn(id)=>fn(found)=>if tree.at(store,id).data.kind==1 {Some(id)} else {found}),fn(unit)=>None),fn(unit)=>None);
}
fn next(store:tree.Store,node:u32)->Option<u32> {
    return tree.at(store,node).data.parent.fold(fn(parent)=>tree.index_of(tree.at(store,parent).data.children,node).fold(fn(index)=>
        foldl(tree.at(store,parent).data.children.drop(index+1),None,fn(id)=>fn(found)=>if found==None && tree.at(store,id).data.kind==1 {Some(id)} else {found}),fn(unit)=>None),fn(unit)=>None);
}
fn walk_step(store:tree.Store,table:Results,row:u32,sibling:Bool,state:Walk)->Walk {
    return state.current.fold(fn(id)=>Walk{current:if sibling {previous(store,id)} else {tree.at(store,id).data.parent},found:cell(table,row,id)},fn(unit)=>state);
}
fn relation(store:tree.Store,table:Results,row:u32,node:u32,operation:u32)->Bool {
    let current=if operation==13 || operation==14 {previous(store,node)} else {tree.at(store,node).data.parent};
    if operation==12 || operation==13 {return current.fold(fn(id)=>cell(table,row,id),fn(unit)=>false);}
    return repeat_until(length(store.nodes),Walk{current:current,found:false},fn(state)=>state.current==None || state.found,
        fn(index)=>fn(state)=>walk_step(store,table,row,operation==14,state)).found;
}
fn inverse(store:tree.Store,table:Results,row:u32,node:u32,operation:u32)->Bool {
    if operation==16 {return foldl(tree.at(store,node).data.children,false,fn(child)=>fn(found)=>found || cell(table,row,child));}
    if operation==17 {return next(store,node).fold(fn(id)=>cell(table,row,id),fn(unit)=>false);}
    if operation==18 {
        let walked=repeat_until(length(store.nodes),Walk{current:next(store,node),found:false},fn(state)=>state.current==None || state.found,
            fn(index)=>fn(state)=>state.current.fold(fn(id)=>Walk{current:next(store,id),found:cell(table,row,id)},fn(unit)=>state));
        return walked.found;
    }
    return foldl(range(1,length(store.nodes)+1),false,fn(child)=>fn(found)=>found || cell(table,row,child) && descendant(store,node,child));
}
fn descendant(store:tree.Store,ancestor:u32,node:u32)->Bool {
    return repeat_until(length(store.nodes),Walk{current:tree.at(store,node).data.parent,found:false},fn(state)=>state.found || state.current==None,
        fn(index)=>fn(state)=>state.current.fold(fn(id)=>Walk{current:tree.at(store,id).data.parent,found:id==ancestor},fn(unit)=>state)).found;
}
fn effective_scope(store:tree.Store,scope:u32)->u32 {
    return if tree.at(store,scope).data.kind!=9 {scope} else {foldl(tree.at(store,scope).data.children,0,fn(child)=>fn(found)=>if found==0 && tree.at(store,child).data.kind==1 {child} else {found})};
}
fn multiple(value:Int,divisor:Int)->Bool {
    let powers=repeat_until(64,Powers{value:divisor,powers:[]},fn(state)=>state.value>value,fn(index)=>fn(state)=>Powers{value:state.value*Int(2),powers:state.powers.concat([state.value])}).powers;
    return foldl(range(0,length(powers)),value,fn(index)=>fn(remaining)=>if powers.at_or(length(powers)-index-1,Int(0))<=remaining {remaining-powers.at_or(length(powers)-index-1,Int(0))} else {remaining})==Int(0);
}
fn nth(rule:Rule,position:u32)->Bool {
    let difference=Int(position)-rule.b;
    return if rule.a==0 {difference==0} else {if rule.a>0 {difference>=0 && multiple(difference,rule.a)} else {difference<=0 && multiple(-difference,-rule.a)}};
}
fn of_type(store:tree.Store,node:u32,sibling:u32)->Bool {
    return tree.at(store,node).data.namespace==tree.at(store,sibling).data.namespace && tree.at(store,node).data.name==tree.at(store,sibling).data.name;
}
fn nth_step(store:tree.Store,table:Results,node:u32,rule:Rule,state:Siblings,sibling:u32)->Siblings {
    let selected=tree.at(store,sibling).data.kind==1 && (rule.flags<2 || of_type(store,node,sibling)) && (rule.left==4294967295 || cell(table,rule.left,sibling));
    return Siblings{index:state.index+1,total:state.total+if selected {1} else {0},position:if sibling==node && selected {state.total+1} else {state.position}};
}
fn nth_child(store:tree.Store,table:Results,node:u32,rule:Rule)->Bool {
    let siblings=tree.at(store,node).data.parent.fold(fn(parent)=>tree.at(store,parent).data.children,fn(unit)=>[node]);
    let counted=foldl(siblings,Siblings{index:0,total:0,position:0},fn(sibling)=>fn(state)=>nth_step(store,table,node,rule,state,sibling));
    return counted.position>0 && nth(rule,if rule.flags==1 || rule.flags==3 {counted.total-counted.position+1} else {counted.position});
}
fn matches_rule(store:tree.Store,table:Results,scope:u32,node:u32,rule:Rule)->Bool {
    let data=tree.at(store,node).data;
    if rule.operation==6 {return node==effective_scope(store,scope);}
    if rule.operation==8 {return cell(table,rule.left,node) && cell(table,rule.right,node);}
    if rule.operation==9 {return cell(table,rule.left,node) || cell(table,rule.right,node);}
    if data.kind!=1 {return false;}
    if rule.operation==1 {return namespace(rule,if length(data.namespace)==0 {None} else {Some(data.namespace)}) && (length(rule.name)==0 || data.name==if html(store,node) {names.lowercase(rule.name)} else {rule.name});}
    if rule.operation==2 || rule.operation==3 {return identity(store,node,rule);}
    if rule.operation==4 {return foldl(data.attributes,false,fn(item)=>fn(found)=>found || attribute(store,node,rule,item));}
    if rule.operation==5 {return data.parent.fold(fn(parent)=>tree.at(store,parent).data.kind==9,fn(unit)=>false);}
    if rule.operation==7 {return nth_child(store,table,node,rule);}
    if rule.operation==10 {return !cell(table,rule.left,node);}
    if rule.operation<=14 {return cell(table,rule.right,node) && relation(store,table,rule.left,node,rule.operation);}
    return inverse(store,table,rule.left,node,rule.operation);
}
fn evaluate(program:Program,store:tree.Store,scope:u32,budget:u64)->Result<Results,Failure> {
    if !valid(program) {return Err(Failure.InvalidProgram);}
    if !tree.valid(store,scope) {return Err(Failure.InvalidNode);}
    let count=word_widen_u32_to_u64(length(store.nodes));
    if count>65535 || length(program.rules)>65535 {return Err(Failure.Budget);}
    let estimated=foldl(program.rules,word_widen_u32_to_u64(0),fn(rule)=>fn(total)=>total+count*if rule.operation==15 {count*count} else {if rule.operation==7 || rule.operation>=11 {count} else {word_widen_u32_to_u64(1)}});
    if estimated>budget {return Err(Failure.Budget);}
    return Ok(foldl(program.rules,Results{rows:[]},fn(rule)=>fn(table)=>Results{rows:table.rows.concat([range(1,length(store.nodes)+1).map(fn(node)=>matches_rule(store,table,scope,node,rule))])}));
}
fn greater(a:Specificity,b:Specificity)->Bool {return a.ids>b.ids || a.ids==b.ids && (a.classes>b.classes || a.classes==b.classes && a.types>b.types);}
fn best(program:Program,table:Results,node:u32)->Match {
    return foldl(program.selectors,Match{matched:false,specificity:zero()},fn(selector)=>fn(best)=>if cell(table,selector.rule,node) {
        Match{matched:true,specificity:if !best.matched || greater(selector.specificity,best.specificity) {selector.specificity} else {best.specificity}}
    } else {best});
}
fn matches(program:Program,store:tree.Store,scope:u32,node:u32,budget:u64)->Result<Match,Failure> {
    return if !tree.valid(store,node) {Err(Failure.InvalidNode)} else {evaluate(program,store,scope,budget).fold(fn(table)=>Ok(if tree.at(store,node).data.kind==1 {best(program,table,node)} else {Match{matched:false,specificity:zero()}}),fn(error)=>Err(error))};
}
fn select(program:Program,store:tree.Store,root:u32,scope:u32,include_root:Bool,budget:u64)->Result<List<u32>,Failure> {
    return evaluate(program,store,scope,budget).fold(fn(table)=>tree.snapshot(store,root).fold(fn(snapshot)=>document.preorder(snapshot,root).fold(fn(order)=>
        Ok(foldl(order,[],fn(node)=>fn(result)=>if tree.at(store,node).data.kind==1 && (include_root || node!=root) && best(program,table,node).matched {result.concat([node])} else {result})),fn(error)=>Err(Failure.InvalidTree)),fn(error)=>Err(Failure.InvalidTree)),fn(error)=>Err(error));
}
