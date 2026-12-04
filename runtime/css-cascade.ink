module Ink.Web.CSSCascade;
import "css-selectors.ink" as selectors;

// Ordering of already eligible, validated, expanded declarations. Property
// grammar, matching/relevance, layer construction and CSS-wide rollback are
// separate operations; sorting tokens is not computed-value resolution.
// A context ordinal is assigned by the host in shadow-including tree order.
// Layer ordinals include the implicit final segment of each nested layer.
enum Origin { UserAgent, User, PresentationalHint, Author, Animation, Transition, }
record Weight {
    origin:Origin, important:Bool, context:u32, attached:Bool,
    layer:Option<u32>, specificity:selectors.Specificity,
    scope:Option<u32>, order:u32,
}
record Declaration { property:List<u32>, value:List<u32>, weight:Weight, source:u32, }
record Insertion { declarations:List<Declaration>, inserted:Bool, }
enum Failure { InvalidDeclaration, Budget, }

fn default_weight()->Weight {
    return Weight{origin:Origin.Author,important:false,context:0,attached:false,
        layer:None,specificity:selectors.zero(),scope:None,order:0};
}
fn valid(item:Declaration)->Bool {
    let w=item.weight;
    if length(item.property)==0 || !foldl(item.property.concat(item.value),true,fn(unit)=>fn(valid)=>valid && unit<=65535) {return false;}
    if w.important && (w.origin==Origin.Animation || w.origin==Origin.Transition || w.origin==Origin.PresentationalHint) {return false;}
    return !w.attached || w.origin==Origin.Author && w.layer==None && w.specificity==selectors.zero() && w.scope==None;
}
fn origin(weight:Weight)->u32 {
    if weight.origin==Origin.Transition {return 8;}
    if weight.important {return if weight.origin==Origin.UserAgent {7} else {if weight.origin==Origin.User {6} else {5}};}
    return if weight.origin==Origin.Animation {4} else {if weight.origin==Origin.Author {3} else {if weight.origin==Origin.PresentationalHint {2} else {if weight.origin==Origin.User {1} else {0}}}};
}
fn layer_greater(a:Weight,b:Weight)->Bool {
    return a.layer.fold(fn(a_layer)=>b.layer.fold(fn(b_layer)=>if a.important {a_layer<b_layer} else {a_layer>b_layer},fn(unit)=>a.important),
        fn(unit)=>b.layer.fold(fn(layer)=>!a.important,fn(unit)=>false));
}
fn scope_greater(a:Option<u32>,b:Option<u32>)->Bool {
    return a.fold(fn(a_hops)=>b.fold(fn(b_hops)=>a_hops<b_hops,fn(unit)=>true),fn(unit)=>false);
}
fn greater(a:Weight,b:Weight)->Bool {
    if origin(a)!=origin(b) {return origin(a)>origin(b);}
    if a.context!=b.context {return if a.important {a.context>b.context} else {a.context<b.context};}
    if a.attached!=b.attached {return a.attached;}
    if a.layer!=b.layer {return layer_greater(a,b);}
    if a.specificity!=b.specificity {return selectors.greater(a.specificity,b.specificity);}
    if a.scope!=b.scope {return scope_greater(a.scope,b.scope);}
    return a.order>b.order;
}
fn insert(declarations:List<Declaration>,item:Declaration)->List<Declaration> {
    let inserted=foldl(declarations,Insertion{declarations:[],inserted:false},fn(current)=>fn(result)=>
        if !result.inserted && greater(item.weight,current.weight) {
            Insertion{declarations:result.declarations.concat([item,current]),inserted:true}
        } else {Insertion{..result,declarations:result.declarations.concat([current])}});
    return if inserted.inserted {inserted.declarations} else {inserted.declarations.concat([item])};
}
fn ordered(declarations:List<Declaration>,budget:u64)->Result<List<Declaration>,Failure> {
    let n=word_widen_u32_to_u64(length(declarations));
    if n>65535 || n*n>budget {return Err(Failure.Budget);}
    if !foldl(declarations,true,fn(item)=>fn(result)=>result && valid(item)) {return Err(Failure.InvalidDeclaration);}
    return Ok(foldl(declarations,[],fn(item)=>fn(result)=>insert(result,item)));
}
fn for_property(declarations:List<Declaration>,property:List<u32>)->List<Declaration> {
    return foldl(declarations,[],fn(item)=>fn(result)=>if item.property==property {result.concat([item])} else {result});
}
