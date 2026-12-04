module Ink.Web.Relational;
import "value.ink" as v;
import "completion.ink" as c;
import "operations.ink" as operations;
import "text.ink" as text;

// IsLessThan over already primitive operands. None is unordered, not false.
// Observable ToPrimitive work belongs to Machine and precedes this function.
fn ordered(value:Bool)->Result<Option<Bool>,c.Failure> {return Ok(Some(value));}
fn unordered()->Result<Option<Bool>,c.Failure> {return Ok(None);}
fn number_less(a:f64,b:v.Value)->Result<Option<Bool>,c.Failure> {
    return match b {
        v.Value.Number(n)=>if is_nan(a) || is_nan(n) {unordered()} else {ordered(a<n)},
        v.Value.BigInteger(n)=>if is_nan(a) {unordered()} else {ordered(operations.less_number_big(a,n))},
        v.Value.Undefined=>Err(c.Failure.InvalidState),v.Value.Null=>Err(c.Failure.InvalidState),v.Value.Boolean(x)=>Err(c.Failure.InvalidState),v.Value.Text(s)=>Err(c.Failure.InvalidState),v.Value.Symbol(id)=>Err(c.Failure.InvalidState),v.Value.Object(id)=>Err(c.Failure.InvalidState),
    };
}
fn bigint_less(a:Int,b:v.Value)->Result<Option<Bool>,c.Failure> {
    return match b {
        v.Value.Number(n)=>if is_nan(n) {unordered()} else {ordered(operations.less_big_number(a,n))},
        v.Value.BigInteger(n)=>ordered(a<n),
        v.Value.Undefined=>Err(c.Failure.InvalidState),v.Value.Null=>Err(c.Failure.InvalidState),v.Value.Boolean(x)=>Err(c.Failure.InvalidState),v.Value.Text(s)=>Err(c.Failure.InvalidState),v.Value.Symbol(id)=>Err(c.Failure.InvalidState),v.Value.Object(id)=>Err(c.Failure.InvalidState),
    };
}
fn numeric_values(a:v.Value,b:v.Value)->Result<Option<Bool>,c.Failure> {
    return match a {
        v.Value.Number(n)=>number_less(n,b),v.Value.BigInteger(n)=>bigint_less(n,b),
        v.Value.Undefined=>Err(c.Failure.InvalidState),v.Value.Null=>Err(c.Failure.InvalidState),v.Value.Boolean(x)=>Err(c.Failure.InvalidState),v.Value.Text(s)=>Err(c.Failure.InvalidState),v.Value.Symbol(id)=>Err(c.Failure.InvalidState),v.Value.Object(id)=>Err(c.Failure.InvalidState),
    };
}
fn numeric_right(a:v.Value,b:v.Value)->Result<Option<Bool>,c.Failure> {
    let right=operations.numeric(b);
    return right.failure.fold(fn(error)=>Err(error),fn(unit)=>numeric_values(a,right.value));
}
fn numeric(a:v.Value,b:v.Value)->Result<Option<Bool>,c.Failure> {
    let left=operations.numeric(a);
    return left.failure.fold(fn(error)=>Err(error),fn(unit)=>numeric_right(left.value,b));
}
fn text_less(a:List<u32>,b:v.Value)->Result<Option<Bool>,c.Failure> {
    return match b {
        v.Value.Text(s)=>ordered(text.less(a,s)),
        v.Value.BigInteger(n)=>text.to_bigint(a).fold(fn(integer)=>ordered(integer<n),fn(unit)=>unordered()),
        v.Value.Undefined=>numeric(v.Value.Text(a),b),v.Value.Null=>numeric(v.Value.Text(a),b),v.Value.Boolean(x)=>numeric(v.Value.Text(a),b),v.Value.Number(n)=>numeric(v.Value.Text(a),b),v.Value.Symbol(id)=>numeric(v.Value.Text(a),b),v.Value.Object(id)=>numeric(v.Value.Text(a),b),
    };
}
fn bigint_left(a:Int,b:v.Value)->Result<Option<Bool>,c.Failure> {
    return match b {
        v.Value.Text(s)=>text.to_bigint(s).fold(fn(integer)=>ordered(a<integer),fn(unit)=>unordered()),
        v.Value.Undefined=>numeric(v.Value.BigInteger(a),b),v.Value.Null=>numeric(v.Value.BigInteger(a),b),v.Value.Boolean(x)=>numeric(v.Value.BigInteger(a),b),v.Value.Number(n)=>numeric(v.Value.BigInteger(a),b),v.Value.BigInteger(n)=>numeric(v.Value.BigInteger(a),b),v.Value.Symbol(id)=>numeric(v.Value.BigInteger(a),b),v.Value.Object(id)=>numeric(v.Value.BigInteger(a),b),
    };
}
fn less(a:v.Value,b:v.Value)->Result<Option<Bool>,c.Failure> {
    return match a {
        v.Value.Text(s)=>text_less(s,b),v.Value.BigInteger(n)=>bigint_left(n,b),
        v.Value.Undefined=>numeric(a,b),v.Value.Null=>numeric(a,b),v.Value.Boolean(x)=>numeric(a,b),v.Value.Number(n)=>numeric(a,b),v.Value.Symbol(id)=>numeric(a,b),v.Value.Object(id)=>numeric(a,b),
    };
}
fn compare(operation:u32,a:v.Value,b:v.Value)->c.Evaluation {
    let result=if operation==10 || operation==11 {less(b,a)} else {less(a,b)};
    return if operation!=9 && operation!=10 && operation!=11 && operation!=12 {c.failure(c.Failure.InvalidState)} else {
        result.fold(fn(value)=>c.value(v.Value.Boolean(value.fold(fn(less)=>if operation==10 || operation==12 {!less} else {less},fn(unit)=>false))),fn(error)=>c.failure(error))
    };
}
