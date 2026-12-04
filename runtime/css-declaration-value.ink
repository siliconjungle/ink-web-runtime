module Ink.Web.CSSDeclarationValue;
import "css-parser.ink" as parser;
import "css-lexer.ink" as lexer;

// setProperty parses a value, never a synthetic 'name:value' declaration.
// This preserves top-level !important rejection and original interior comments.
// Property eligibility, typed values and canonical CSSOM formatting are separate.
record Value { arena:parser.Values, roots:List<u32>, start:u32, end:u32, raw:List<u32>, }
fn capture(arena:parser.Values,roots:List<u32>,custom:Bool)->Result<Value,parser.Failure> {
    let items=parser.trim_roots(arena,roots);
    if !parser.generic_value_valid(arena,items,custom) || foldl(items,false,fn(index)=>fn(found)=>found || parser.token(arena,index).kind==17) {return Err(parser.Failure.Syntax);}
    let start=if length(items)==0 {0} else {arena.source.spans.at_or(items.at_or(0,0),parser.Span{start:0,end:0}).start};
    let last=items.at_or(length(items)-if length(items)>0 {1} else {0},0);
    let end=if length(items)==0 {0} else {arena.source.spans.at_or(arena.after.at_or(last,1)-1,parser.Span{start:0,end:0}).end};
    return Ok(Value{arena:arena,roots:items,start:start,end:end,raw:arena.source.normalized.drop(start).take(end-start)});
}
fn parse(input:List<u32>,custom:Bool,profile:lexer.Profile,limits:parser.Limits)->Result<Value,parser.Failure> {
    return parser.parse(input,profile,limits).fold(fn(arena)=>capture(arena,parser.roots(arena,0,length(arena.source.tokens)),custom),fn(error)=>Err(error));
}
