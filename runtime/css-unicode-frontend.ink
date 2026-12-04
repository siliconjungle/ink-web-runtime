module Ink.Web.CSSUnicodeFrontend;
import "css-unicode-range.ink" as ranges;
record Capture { ok:Bool, normalized:List<u32>, ranges:List<ranges.Range>, spans:List<ranges.Span>, failure:u32, }
record Serialized { ok:Bool, text:List<u32>, failure:u32, }
fn code(error:ranges.Failure)->u32 {return match error {ranges.Failure.InvalidInput=>1,ranges.Failure.Syntax=>2,ranges.Failure.Budget=>3};}
fn css_unicode_capture(input:List<u32>,max_ranges:u32)->Capture {
    return ranges.parse(input,ranges.Limits{input:8000000,ranges:max_ranges,work:100000000}).fold(
        fn(value)=>Capture{ok:true,normalized:value.normalized,ranges:value.ranges,spans:value.spans,failure:0},
        fn(error)=>Capture{ok:false,normalized:[],ranges:[],spans:[],failure:code(error)});
}
fn css_unicode_serialize(input:List<ranges.Range>,max_output:u32)->Serialized {
    return ranges.serialize(input,max_output).fold(fn(value)=>Serialized{ok:true,text:value,failure:0},fn(error)=>Serialized{ok:false,text:[],failure:code(error)});
}
