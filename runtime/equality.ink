module Ink.Web.Equality;
import "value.ink" as v;
import "text.ink" as text;
import "completion.ink" as c;

// Primitive comparison only. Observable object conversion is queued by Machine.
// No Number conversion of a BigInt: mixed comparison uses exact Int extraction.
fn boolean_number(value:v.Value)->v.Value {
    return match value {
        v.Value.Boolean(b)=>v.Value.Number(if b {1f64} else {0f64}),
        v.Value.Undefined=>value,v.Value.Null=>value,v.Value.Number(n)=>value,v.Value.BigInteger(n)=>value,v.Value.Text(s)=>value,v.Value.Symbol(id)=>value,v.Value.Object(id)=>value,
    };
}
fn mixed_number(integer:Int,number:f64)->Bool {
    return is_finite(number) && number==trunc(number) && int_from_f64(number).fold(fn(n)=>n==integer,fn(unit)=>false);
}
fn number_equal(number:f64,right:v.Value)->Bool {
    return match right {
        v.Value.Text(s)=>number==text.to_number(s),
        v.Value.BigInteger(n)=>mixed_number(n,number),
        v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(b)=>false,v.Value.Number(n)=>number==n,v.Value.Symbol(id)=>false,v.Value.Object(id)=>false,
    };
}
fn bigint_equal(integer:Int,right:v.Value)->Bool {
    return match right {
        v.Value.Text(s)=>text.to_bigint(s).fold(fn(n)=>integer==n,fn(unit)=>false),
        v.Value.Number(n)=>mixed_number(integer,n),
        v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(b)=>false,v.Value.BigInteger(n)=>integer==n,v.Value.Symbol(id)=>false,v.Value.Object(id)=>false,
    };
}
fn primitive_kind(value:v.Value)->Bool {return v.kind(value)>=3 && v.kind(value)<=6;}
fn needs_conversion(left:v.Value,right:v.Value)->Bool {
    return (v.kind(left)==7 && primitive_kind(right)) || (v.kind(right)==7 && primitive_kind(left));
}
fn compare(left:v.Value,right:v.Value)->Result<Bool,c.Failure> {
    let a=boolean_number(left);
    let b=boolean_number(right);
    if v.kind(a)==v.kind(b) {return Ok(v.strict_equal(a,b));}
    if v.kind(a)<=1 && v.kind(b)<=1 {return Ok(true);}
    if needs_conversion(a,b) {return Err(c.Failure.Capability);}
    return Ok(compare_values(a,b));
}
fn text_equal(string:List<u32>,right:v.Value)->Bool {
    return match right {
        v.Value.Number(n)=>number_equal(n,v.Value.Text(string)),v.Value.BigInteger(n)=>bigint_equal(n,v.Value.Text(string)),
        v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(x)=>false,v.Value.Text(t)=>string==t,v.Value.Symbol(id)=>false,v.Value.Object(id)=>false,
    };
}
fn compare_values(a:v.Value,b:v.Value)->Bool {
    return match a {
        v.Value.Number(n)=>number_equal(n,b),v.Value.BigInteger(n)=>bigint_equal(n,b),v.Value.Text(s)=>text_equal(s,b),
        v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(x)=>false,v.Value.Symbol(id)=>false,v.Value.Object(id)=>false,
    };
}
fn same_number(a:f64,b:f64,zero:Bool)->Bool {
    return if is_nan(a) && is_nan(b) {true} else {
        if a==0f64 && b==0f64 {zero || f64_bits(a)==f64_bits(b)} else {a==b}
    };
}
fn same_number_right(x:f64,b:v.Value,zero:Bool)->Bool {
    return match b {
        v.Value.Number(y)=>same_number(x,y,zero),
        v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(y)=>false,v.Value.BigInteger(y)=>false,v.Value.Text(y)=>false,v.Value.Symbol(y)=>false,v.Value.Object(y)=>false,
    };
}
fn same(a:v.Value,b:v.Value,zero:Bool)->Bool {
    return match a {
        v.Value.Number(x)=>same_number_right(x,b,zero),
        v.Value.Undefined=>v.strict_equal(a,b),v.Value.Null=>v.strict_equal(a,b),v.Value.Boolean(x)=>v.strict_equal(a,b),v.Value.BigInteger(x)=>v.strict_equal(a,b),v.Value.Text(x)=>v.strict_equal(a,b),v.Value.Symbol(x)=>v.strict_equal(a,b),v.Value.Object(x)=>v.strict_equal(a,b),
    };
}
fn same_value(a:v.Value,b:v.Value)->Bool {return same(a,b,false);}
fn same_value_zero(a:v.Value,b:v.Value)->Bool {return same(a,b,true);}
