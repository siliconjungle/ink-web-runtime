module Ink.Web.Value;

// Ordinary values, not new core primitives. Heap/environment allocation and
// object operations are separate runtime libraries still being implemented.
// Strings preserve UTF-16 code units, including lone surrogates.
enum Value {
    Undefined, Null, Boolean(Bool), Number(f64), BigInteger(Int),
    Text(List<u32>), Symbol(u64), Object(u64),
}

fn kind(value:Value)->u32 {
    return match value {
        Value.Undefined => 0, Value.Null => 1, Value.Boolean(v) => 2,
        Value.Number(v) => 3, Value.BigInteger(v) => 4, Value.Text(v) => 5,
        Value.Symbol(v) => 6, Value.Object(v) => 7,
    };
}

fn truthy(value:Value)->Bool {
    return match value {
        Value.Undefined => false,
        Value.Null => false,
        Value.Boolean(v) => v,
        Value.Number(v) => !is_nan(v) && v!=0f64,
        Value.BigInteger(v) => v!=Int(0),
        Value.Text(v) => length(v)!=0,
        Value.Symbol(v) => true,
        Value.Object(v) => true,
    };
}

fn strict_equal(a:Value,b:Value)->Bool {
    return match a {
        Value.Undefined => a==b,
        Value.Null => a==b,
        Value.Boolean(x) => a==b,
        Value.Number(x) => match b {
            Value.Number(y) => x==y,
            Value.Undefined => false,
            Value.Null => false,
            Value.Boolean(y) => false,
            Value.BigInteger(y) => false,
            Value.Text(y) => false,
            Value.Symbol(y) => false,
            Value.Object(y) => false,
        },
        Value.BigInteger(x) => a==b,
        Value.Text(x) => a==b,
        Value.Symbol(x) => a==b,
        Value.Object(x) => a==b,
    };
}

fn string_at(value:List<u32>,index:u32)->Value {
    return if index<length(value) {
        Value.Text([value.at_or(index,0)])
    } else {Value.Undefined};
}

fn valid_code_units(value:List<u32>)->Bool {
    return foldl(value,true,fn(unit)=>fn(valid)=>valid && unit<=65535);
}
