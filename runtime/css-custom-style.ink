module Ink.Web.CSSCustomStyle;
import "css-custom-properties.ink" as variables;
import "css-components.ink" as components;
import "css-stylesheet.ink" as stylesheet;
import "css-cascade.ink" as cascade;
import "dom-tree.ink" as tree;
record Source { source:u32, rule:u32, name:List<u32>, raw:List<u32>, tokens:List<components.Token>, }
record Style { schema:u32, stylesheet:stylesheet.Stylesheet, sources:List<Source>, }
record Inline { name:List<u32>, declaration:variables.Declaration, }
record Preparing { properties:List<variables.Property>, failed:Bool, }
enum Failure { InvalidStyle, InvalidNode, Matching, Variables(variables.Failure), }
fn missing_source()->Source {return Source{source:0,rule:0,name:[],raw:[],tokens:[]};}
fn source_for(style:Style,id:u32)->Option<Source> {
    return foldl(style.sources,None,fn(source)=>fn(found)=>if source.source==id {Some(source)} else {found});
}
fn source_matches(source:Source,rule:u32,item:stylesheet.SyntaxDeclaration)->Bool {
    return source.rule==rule && source.source==item.source && source.name==item.property && source.raw==item.value;
}
fn valid_declaration(style:Style,rule:u32,item:stylesheet.SyntaxDeclaration)->Bool {
    return source_for(style,item.source).fold(fn(source)=>source_matches(source,rule,item),fn(unit)=>false);
}
fn valid_source(style:Style,index:u32)->Bool {
    let source=style.sources.at_or(index,missing_source());
    return !foldl(style.sources.take(index),false,fn(previous)=>fn(found)=>found || previous.source==source.source) &&
        foldl(style.stylesheet.rules.at_or(source.rule,stylesheet.Rule{program:0,layer:None,declarations:[]}).declarations,false,
            fn(item)=>fn(found)=>found || source_matches(source,source.rule,item)) &&
        foldl(source.tokens,true,fn(token)=>fn(valid)=>valid && token.kind>=1 && token.kind<=24 && token.flags<=1 && components.units(token.raw) && components.units(token.value) && components.units(token.number));
}
fn valid(style:Style)->Bool {
    return style.schema==1 && stylesheet.valid(style.stylesheet) && length(style.sources)<=65535 &&
        foldl(components.range(length(style.sources)),true,fn(index)=>fn(valid)=>valid && valid_source(style,index)) &&
        foldl(components.range(length(style.stylesheet.rules)),true,fn(index)=>fn(valid)=>valid && foldl(style.stylesheet.rules.at_or(index,stylesheet.Rule{program:0,layer:None,declarations:[]}).declarations,true,
            fn(item)=>fn(valid)=>valid && valid_declaration(style,index,item)));
}
fn add(properties:List<variables.Property>,name:List<u32>,declaration:variables.Declaration)->List<variables.Property> {
    if !components.custom_name(name) {return properties;}
    return variables.property_index(properties,name).fold(fn(index)=>add_existing(properties,index,declaration),
        fn(unit)=>properties.concat([variables.Property{name:name,declarations:[declaration]}]));
}
fn add_existing(properties:List<variables.Property>,index:u32,declaration:variables.Declaration)->List<variables.Property> {
    let property=properties.at_or(index,variables.Property{name:[],declarations:[]});
    return buffer(properties).set(index,variables.Property{..property,declarations:property.declarations.concat([declaration])}).freeze();
}
fn candidate(style:Style,result:Preparing,item:stylesheet.Candidate)->Preparing {
    if !components.custom_name(item.syntax.property) {return result;}
    return source_for(style,item.syntax.source).fold(fn(source)=>Preparing{..result,properties:add(result.properties,source.name,
        variables.Declaration{tokens:source.tokens,weight:item.weight,rule:source.rule,source:source.source,animation_tainted:false})},fn(unit)=>Preparing{..result,failed:true});
}
fn prepared(style:Style,candidates:List<stylesheet.Candidate>,inline:List<Inline>)->Preparing {
    let result=foldl(candidates,Preparing{properties:[],failed:false},fn(item)=>fn(result)=>candidate(style,result,item));
    return Preparing{..result,properties:foldl(inline,result.properties,fn(item)=>fn(properties)=>add(properties,item.name,item.declaration))};
}
fn evaluate_prepared(result:Preparing,parent:variables.Environment,profile:variables.Profile,limits:variables.Limits)->Result<variables.Environment,Failure> {
    return if result.failed {Err(Failure.InvalidStyle)} else {variables.evaluate(result.properties,parent,profile,limits).fold(fn(value)=>Ok(value),fn(error)=>Err(Failure.Variables(error)))};
}
fn evaluate(style:Style,inline:List<Inline>,store:tree.Store,scope:u32,node:u32,parent:variables.Environment,profile:variables.Profile,limits:variables.Limits,matching_budget:u64)->Result<variables.Environment,Failure> {
    if !valid(style) {return Err(Failure.InvalidStyle);}
    if !tree.valid(store,node) || !tree.valid(store,scope) {return Err(Failure.InvalidNode);}
    return stylesheet.candidates(style.stylesheet,store,scope,node,cascade.Origin.Author,0,matching_budget).fold(
        fn(candidates)=>evaluate_prepared(prepared(style,candidates,inline),parent,profile,limits),fn(error)=>Err(Failure.Matching));
}
