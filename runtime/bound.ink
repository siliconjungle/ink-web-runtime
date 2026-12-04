module Ink.Web.Bound;
import "value.ink" as v;

// Internal slots are independent of visible properties, including prototype,
// length and name. Constructor capability is fixed when the wrapper is made.
record Function { target:v.Value, receiver:v.Value, arguments:List<v.Value>, constructable:Bool, }
fn arity(value:v.Value,count:u32)->f64 {
    return match value {
        v.Value.Number(n)=>if is_nan(n) || n<=0f64 {0f64} else {remaining(trunc(n)-f64_from_u32(count))},
        v.Value.Undefined=>0f64,v.Value.Null=>0f64,v.Value.Boolean(b)=>0f64,v.Value.Text(s)=>0f64,v.Value.BigInteger(n)=>0f64,v.Value.Symbol(id)=>0f64,v.Value.Object(id)=>0f64,
    };
}
fn remaining(value:f64)->f64 {return if value>0f64 {value} else {0f64};}
fn name(value:v.Value)->List<u32> {
    let suffix:List<u32>=match value {
        v.Value.Text(s)=>s,v.Value.Undefined=>[],v.Value.Null=>[],v.Value.Boolean(b)=>[],v.Value.Number(n)=>[],v.Value.BigInteger(n)=>[],v.Value.Symbol(id)=>[],v.Value.Object(id)=>[],
    };
    return [98,111,117,110,100,32].concat(suffix);
}
fn capacity(prefix:List<v.Value>,arguments:List<v.Value>)->Bool {
    return word_widen_u32_to_u64(length(prefix))+word_widen_u32_to_u64(length(arguments))<=4294967295;
}
