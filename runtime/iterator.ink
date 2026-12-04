module Ink.Web.Iterator;
import "value.ink" as v;

// Array values/keys/entries use kinds 0/1/2; strings use kind 3. Array lengths
// are read afresh for each next(), and indices retain the safe-integer domain.
record Cursor { kind:u32, source:v.Value, index:f64, done:Bool, }
record Prototypes { iterator:u64, array:u64, string:u64, }
fn cursor(kind:u32,source:v.Value)->Cursor {return Cursor{kind:kind,source:source,index:0f64,done:false};}
fn empty()->Cursor {return cursor(0,v.Value.Undefined);}
fn finish(cursor:Cursor)->Cursor {return Cursor{..cursor,source:v.Value.Undefined,done:true};}
fn advance(cursor:Cursor,index:f64)->Cursor {return Cursor{..cursor,index:index};}
fn string_value(value:v.Value)->List<u32> {return match value {
    v.Value.Text(s)=>s,v.Value.Undefined=>[],v.Value.Null=>[],v.Value.Boolean(b)=>[],v.Value.Number(n)=>[],
    v.Value.BigInteger(n)=>[],v.Value.Symbol(id)=>[],v.Value.Object(id)=>[],
};}
fn width(text:List<u32>,index:u32)->u32 {
    let first=text.at_or(index,0);
    let second=text.at_or(index+1,0);
    return if first>=55296 && first<=56319 && index+1<length(text) && second>=56320 && second<=57343 {2} else {1};
}
