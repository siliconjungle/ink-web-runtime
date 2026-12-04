module Ink.Web.CSSFontFace;
import "css-parser.ink" as parser;
import "css-rules.ink" as rules;
import "css-components.ink" as components;
import "css-unicode-range.ink" as unicode;
import "text.ink" as text;

// One production descriptor adapter. Other font descriptors must be delegated
// to their own grammars; this module is not a complete font-face parser/engine.
enum Failure { InvalidDescriptor, InvalidInput, Budget, }
record Resolved { descriptor:unicode.Descriptor, start:u32, end:u32, }
record Binding { parent:u32, declaration:u32, value:Resolved, }
record Collecting { bindings:List<Binding>, failure:Option<Failure>, }

fn handles(context:rules.Context,item:parser.Declaration)->Bool {
    return context.kind==1 && components.lower(context.name)==text.code_units("font-face") && item.name==text.code_units("unicode-range");
}
fn offset(values:parser.Values,index:u32)->u32 {return values.source.spans.at_or(index,parser.Span{start:length(values.source.normalized),end:length(values.source.normalized)}).start;}
fn end_offset(values:parser.Values,index:u32)->u32 {return values.source.spans.at_or(values.after.at_or(index,index+1)-1,parser.Span{start:length(values.source.normalized),end:length(values.source.normalized)}).end;}
fn resolve(values:parser.Values,item:parser.Declaration,limits:unicode.Limits)->Result<Resolved,Failure> {
    if item.important || !item.value_valid || length(item.value)==0 {return Err(Failure.InvalidDescriptor);}
    let start=offset(values,item.value.at_or(0,parser.missing()));let end=end_offset(values,item.value.at_or(length(item.value)-1,parser.missing()));
    return unicode.parse(values.source.normalized.drop(start).take(end-start),limits).fold(fn(descriptor)=>Ok(Resolved{descriptor:descriptor,start:start,end:end}),fn(error)=>Err(match error {unicode.Failure.Budget=>Failure.Budget,unicode.Failure.Syntax=>Failure.InvalidDescriptor,unicode.Failure.InvalidInput=>Failure.InvalidInput}));
}
fn inspect(values:parser.Values,context:rules.Context,item:parser.Declaration,limits:unicode.Limits)->Result<Option<Resolved>,Failure> {
    return if handles(context,item) {resolve(values,item,limits).fold(fn(value)=>Ok(Some(value)),fn(error)=>Err(error))} else {Ok(None)};
}
fn add(state:Collecting,parent:u32,index:u32,value:Option<Resolved>)->Collecting {
    return value.fold(fn(resolved)=>Collecting{..state,bindings:state.bindings.concat([Binding{parent:parent,declaration:index,value:resolved}])},fn(unit)=>state);
}
fn collect_step(sheet:rules.Sheet,limits:unicode.Limits,index:u32,state:Collecting)->Collecting {
    if state.failure!=None {return state;}
    let item=sheet.declarations.at_or(index,rules.Declaration{parent:parser.missing(),group:0,value:rules.empty_declaration()});
    let rule=sheet.rules.at_or(item.parent,rules.empty_rule());let context=rules.Context{parent:item.parent,kind:rule.kind,name:rule.name,mode:4};
    return inspect(sheet.values,context,item.value,limits).fold(fn(value)=>add(state,item.parent,index,value),fn(error)=>Collecting{..state,failure:Some(error)});
}
fn bindings(sheet:rules.Sheet,limits:unicode.Limits)->Result<List<Binding>,Failure> {
    let state=foldl(components.range(length(sheet.declarations)),Collecting{bindings:[],failure:None},fn(index)=>fn(state)=>collect_step(sheet,limits,index,state));
    return state.failure.fold(fn(error)=>Err(error),fn(unit)=>Ok(state.bindings));
}
