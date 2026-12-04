module Ink.Web.CSSStylesheet;
import "css-selectors.ink" as selectors;
import "css-cascade.ink" as cascade;
import "dom-tree.ink" as tree;

// Syntax and matched candidates deliberately have different types from the
// validated, expanded declarations accepted by the cascade ordering library.
// Property grammars, aliases, shorthands and computed values are not inferred
// merely because the source parser accepted a declaration.
record SyntaxDeclaration { property:List<u32>, value:List<u32>, important:Bool, order:u32, source:u32, }
record Rule { program:u32, layer:Option<u32>, declarations:List<SyntaxDeclaration>, }
record Stylesheet { schema:u32, programs:List<selectors.Program>, rules:List<Rule>, }
record Candidate { syntax:SyntaxDeclaration, weight:cascade.Weight, }
record Collecting { candidates:List<Candidate>, failed:Bool, }
record Counts { operations:u64, declarations:u64, }
enum Failure { InvalidStylesheet, InvalidNode, Budget, Matching, }

fn valid(sheet:Stylesheet)->Bool {
    return sheet.schema==1 && foldl(sheet.programs,true,fn(program)=>fn(valid)=>valid && selectors.valid(program)) &&
        foldl(sheet.rules,true,fn(rule)=>fn(valid)=>valid && rule.program<length(sheet.programs) &&
            foldl(rule.declarations,true,fn(item)=>fn(valid)=>valid && length(item.property)>0 &&
                foldl(item.property.concat(item.value),true,fn(unit)=>fn(valid)=>valid && unit<=65535)));
}
fn estimated(sheet:Stylesheet,n:u64)->u64 {
    return foldl(sheet.rules,word_widen_u32_to_u64(0),fn(rule)=>fn(total)=>total+word_widen_u32_to_u64(length(rule.declarations))+
        foldl(sheet.programs.at_or(rule.program,selectors.empty()).rules,word_widen_u32_to_u64(0),fn(code)=>fn(total)=>
            total+n*if code.operation==15 {n*n} else {if code.operation==7 || code.operation>=11 {n} else {word_widen_u32_to_u64(1)}}));
}
fn collect_rows(rule:Rule,program:selectors.Program,rows:selectors.Results,node:u32,origin:cascade.Origin,context:u32,result:Collecting)->Collecting {
    let matched=selectors.best(program,rows,node);
    return if !matched.matched {result} else {Collecting{..result,candidates:result.candidates.concat(rule.declarations.map(fn(item)=>
        Candidate{syntax:item,weight:cascade.Weight{origin:origin,important:item.important,context:context,attached:false,
            layer:rule.layer,specificity:matched.specificity,scope:None,order:item.order}}))}};
}
fn collect_rule(sheet:Stylesheet,rule:Rule,store:tree.Store,scope:u32,node:u32,origin:cascade.Origin,context:u32,budget:u64,result:Collecting)->Collecting {
    let program=sheet.programs.at_or(rule.program,selectors.empty());
    return selectors.evaluate(program,store,scope,budget).fold(fn(rows)=>collect_rows(rule,program,rows,node,origin,context,result),fn(error)=>Collecting{..result,failed:true});
}
fn candidates(sheet:Stylesheet,store:tree.Store,scope:u32,node:u32,origin:cascade.Origin,context:u32,budget:u64)->Result<List<Candidate>,Failure> {
    if !valid(sheet) {return Err(Failure.InvalidStylesheet);}
    if !tree.valid(store,scope) || !tree.valid(store,node) {return Err(Failure.InvalidNode);}
    let n=word_widen_u32_to_u64(length(store.nodes));
    let counts=foldl(sheet.rules,Counts{operations:0,declarations:0},fn(rule)=>fn(counts)=>Counts{
        operations:counts.operations+word_widen_u32_to_u64(length(sheet.programs.at_or(rule.program,selectors.empty()).rules)),
        declarations:counts.declarations+word_widen_u32_to_u64(length(rule.declarations))});
    if n>65535 || length(sheet.rules)>65535 || counts.operations>65535 || counts.declarations>65535 {return Err(Failure.Budget);}
    if estimated(sheet,n)>budget {return Err(Failure.Budget);}
    if tree.at(store,node).data.kind!=1 {return Ok([]);}
    let result=foldl(sheet.rules,Collecting{candidates:[],failed:false},fn(rule)=>fn(result)=>collect_rule(sheet,rule,store,scope,node,origin,context,budget,result));
    return if result.failed {Err(Failure.Matching)} else {Ok(result.candidates)};
}
