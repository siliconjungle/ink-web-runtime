module Ink.Web.Operations;
import "value.ink" as v;
import "completion.ink" as c;
import "number.ink" as number;
import "text.ink" as text;

fn numeric(value:v.Value)->c.Evaluation {
    return match value {
        v.Value.Undefined => c.value(v.Value.Number(text.nan())),
        v.Value.Null => c.value(v.Value.Number(0f64)),
        v.Value.Boolean(b) => c.value(v.Value.Number(if b {1f64} else {0f64})),
        v.Value.Number(n) => c.value(value),
        v.Value.BigInteger(n) => c.value(value),
        v.Value.Text(s) => c.value(v.Value.Number(text.to_number(s))),
        v.Value.Symbol(s) => c.failure(c.Failure.Type),
        v.Value.Object(o) => c.failure(c.Failure.Capability),
    };
}
fn to_number(value:v.Value)->c.Evaluation {
    return match value {
        v.Value.BigInteger(n) => c.failure(c.Failure.Type),
        v.Value.Undefined => numeric(value), v.Value.Null => numeric(value),
        v.Value.Boolean(b) => numeric(value), v.Value.Number(n) => numeric(value),
        v.Value.Text(s) => numeric(value), v.Value.Symbol(s) => numeric(value), v.Value.Object(o) => numeric(value),
    };
}
fn to_text(value:v.Value)->c.Evaluation {
    return match value {
        v.Value.Undefined => c.value(v.Value.Text([117,110,100,101,102,105,110,101,100])),
        v.Value.Null => c.value(v.Value.Text([110,117,108,108])),
        v.Value.Boolean(b) => c.value(v.Value.Text(if b {[116,114,117,101]} else {[102,97,108,115,101]})),
        v.Value.Number(n) => c.value(v.Value.Text(text.from_number(n))),
        v.Value.BigInteger(n) => c.failure(c.Failure.Capability),
        v.Value.Text(s) => c.value(value),
        v.Value.Symbol(s) => c.failure(c.Failure.Type),
        v.Value.Object(o) => c.failure(c.Failure.Capability),
    };
}
fn text_value(value:v.Value)->List<u32> {
    return match value {
        v.Value.Text(s) => s,
        v.Value.Undefined => [], v.Value.Null => [], v.Value.Boolean(b) => [],
        v.Value.Number(n) => [], v.Value.BigInteger(n) => [], v.Value.Symbol(s) => [], v.Value.Object(o) => [],
    };
}
fn concatenate_right(a:v.Value,b:v.Value)->c.Evaluation {
    let left=to_text(a);
    return left.failure.fold(fn(error)=>left,fn(unit)=>concatenate_values(left.value,to_text(b)));
}
fn concatenate_values(a:v.Value,b:c.Evaluation)->c.Evaluation {
    return b.failure.fold(fn(error)=>b,fn(unit)=>c.value(v.Value.Text(text_value(a).concat(text_value(b.value)))));
}

fn number_binary(operation:u32,a:f64,b:f64)->c.Evaluation {
    if operation==1 {return c.value(v.Value.Number(a+b));}
    if operation==2 {return c.value(v.Value.Number(a-b));}
    if operation==3 {return c.value(v.Value.Number(a*b));}
    if operation==4 {return c.value(v.Value.Number(a/b));}
    if operation==5 {return c.value(v.Value.Number(number.remainder(a,b)));}
    if operation==15 {return c.value(v.Value.Number(f64_from_i32(number.int32(a) & number.int32(b))));}
    if operation==16 {return c.value(v.Value.Number(f64_from_i32(number.int32(a) | number.int32(b))));}
    if operation==17 {return c.value(v.Value.Number(f64_from_i32(number.int32(a) ^ number.int32(b))));}
    if operation==18 {return c.value(v.Value.Number(f64_from_i32(wrapping_shl(number.int32(a),number.uint32(b)))));}
    if operation==19 {return c.value(v.Value.Number(f64_from_i32(wrapping_shr(number.int32(a),number.uint32(b)))));}
    if operation==20 {return c.value(v.Value.Number(f64_from_u32(wrapping_shr(number.uint32(a),number.uint32(b)))));}
    return c.failure(c.Failure.Capability);
}
fn bigint_binary(operation:u32,a:Int,b:Int)->c.Evaluation {
    if operation==1 {return c.value(v.Value.BigInteger(a+b));}
    if operation==2 {return c.value(v.Value.BigInteger(a-b));}
    if operation==3 {return c.value(v.Value.BigInteger(a*b));}
    if (operation==4 || operation==5) && b==Int(0) {return c.failure(c.Failure.Range);}
    return c.failure(c.Failure.Capability);
}
fn with_number(operation:u32,a:f64,b:v.Value)->c.Evaluation {
    return match b {
        v.Value.Number(n) => number_binary(operation,a,n),
        v.Value.BigInteger(n) => c.failure(c.Failure.Type),
        v.Value.Undefined => c.failure(c.Failure.InvalidState), v.Value.Null => c.failure(c.Failure.InvalidState),
        v.Value.Boolean(b) => c.failure(c.Failure.InvalidState), v.Value.Text(s) => c.failure(c.Failure.InvalidState),
        v.Value.Symbol(s) => c.failure(c.Failure.InvalidState), v.Value.Object(o) => c.failure(c.Failure.InvalidState),
    };
}
fn with_bigint(operation:u32,a:Int,b:v.Value)->c.Evaluation {
    return match b {
        v.Value.BigInteger(n) => bigint_binary(operation,a,n),
        v.Value.Number(n) => c.failure(c.Failure.Type),
        v.Value.Undefined => c.failure(c.Failure.InvalidState), v.Value.Null => c.failure(c.Failure.InvalidState),
        v.Value.Boolean(b) => c.failure(c.Failure.InvalidState), v.Value.Text(s) => c.failure(c.Failure.InvalidState),
        v.Value.Symbol(s) => c.failure(c.Failure.InvalidState), v.Value.Object(o) => c.failure(c.Failure.InvalidState),
    };
}
fn arithmetic_values(operation:u32,a:v.Value,b:v.Value)->c.Evaluation {
    return match a {
        v.Value.Number(n) => with_number(operation,n,b),
        v.Value.BigInteger(n) => with_bigint(operation,n,b),
        v.Value.Undefined => c.failure(c.Failure.InvalidState), v.Value.Null => c.failure(c.Failure.InvalidState),
        v.Value.Boolean(b) => c.failure(c.Failure.InvalidState), v.Value.Text(s) => c.failure(c.Failure.InvalidState),
        v.Value.Symbol(s) => c.failure(c.Failure.InvalidState), v.Value.Object(o) => c.failure(c.Failure.InvalidState),
    };
}
fn arithmetic_right(operation:u32,a:v.Value,b:v.Value)->c.Evaluation {
    let right=numeric(b);
    return right.failure.fold(fn(error)=>right,fn(unit)=>arithmetic_values(operation,a,right.value));
}
fn arithmetic(operation:u32,a:v.Value,b:v.Value)->c.Evaluation {
    let left=numeric(a);
    return left.failure.fold(fn(error)=>left,fn(unit)=>arithmetic_right(operation,left.value,b));
}
fn add(a:v.Value,b:v.Value)->c.Evaluation {
    if v.kind(a)==7 || v.kind(b)==7 {return c.failure(c.Failure.Capability);}
    return if v.kind(a)==5 || v.kind(b)==5 {concatenate_right(a,b)} else {arithmetic(1,a,b)};
}

fn less_big_number(a:Int,b:f64)->Bool {
    if is_nan(b) {return false;}
    if !is_finite(b) {return b>0f64;}
    return int_from_f64(b).fold(fn(integer)=>a<integer || (a==integer && b>trunc(b)),fn(unit)=>false);
}
fn less_number_big(a:f64,b:Int)->Bool {
    if is_nan(a) {return false;}
    if !is_finite(a) {return a<0f64;}
    return int_from_f64(a).fold(fn(integer)=>integer<b || (integer==b && a<trunc(a)),fn(unit)=>false);
}
fn number_less(a:f64,b:v.Value)->c.Evaluation {
    return match b {
        v.Value.Number(n) => c.value(v.Value.Boolean(a<n)),
        v.Value.BigInteger(n) => c.value(v.Value.Boolean(less_number_big(a,n))),
        v.Value.Undefined => c.failure(c.Failure.InvalidState), v.Value.Null => c.failure(c.Failure.InvalidState),
        v.Value.Boolean(b) => c.failure(c.Failure.InvalidState), v.Value.Text(s) => c.failure(c.Failure.InvalidState),
        v.Value.Symbol(s) => c.failure(c.Failure.InvalidState), v.Value.Object(o) => c.failure(c.Failure.InvalidState),
    };
}
fn bigint_less(a:Int,b:v.Value)->c.Evaluation {
    return match b {
        v.Value.Number(n) => c.value(v.Value.Boolean(less_big_number(a,n))),
        v.Value.BigInteger(n) => c.value(v.Value.Boolean(a<n)),
        v.Value.Undefined => c.failure(c.Failure.InvalidState), v.Value.Null => c.failure(c.Failure.InvalidState),
        v.Value.Boolean(b) => c.failure(c.Failure.InvalidState), v.Value.Text(s) => c.failure(c.Failure.InvalidState),
        v.Value.Symbol(s) => c.failure(c.Failure.InvalidState), v.Value.Object(o) => c.failure(c.Failure.InvalidState),
    };
}
fn compare_values(a:v.Value,b:v.Value)->c.Evaluation {
    return match a {
        v.Value.Number(n) => number_less(n,b), v.Value.BigInteger(n) => bigint_less(n,b),
        v.Value.Undefined => c.failure(c.Failure.InvalidState), v.Value.Null => c.failure(c.Failure.InvalidState),
        v.Value.Boolean(b) => c.failure(c.Failure.InvalidState), v.Value.Text(s) => c.failure(c.Failure.InvalidState),
        v.Value.Symbol(s) => c.failure(c.Failure.InvalidState), v.Value.Object(o) => c.failure(c.Failure.InvalidState),
    };
}
fn compare_right(a:v.Value,b:v.Value)->c.Evaluation {
    let right=numeric(b);
    return right.failure.fold(fn(error)=>right,fn(unit)=>compare_values(a,right.value));
}
fn compare_numeric(a:v.Value,b:v.Value)->c.Evaluation {
    let left=numeric(a);
    return left.failure.fold(fn(error)=>left,fn(unit)=>compare_right(left.value,b));
}
fn compare_text(a:List<u32>,b:v.Value)->c.Evaluation {
    return match b {
        v.Value.Text(s) => c.value(v.Value.Boolean(text.less(a,s))),
        v.Value.BigInteger(n) => c.value(v.Value.Boolean(text.to_bigint(a).fold(fn(integer)=>integer<n,fn(unit)=>false))),
        v.Value.Undefined => compare_numeric(v.Value.Text(a),b), v.Value.Null => compare_numeric(v.Value.Text(a),b),
        v.Value.Boolean(x) => compare_numeric(v.Value.Text(a),b), v.Value.Number(n) => compare_numeric(v.Value.Text(a),b),
        v.Value.Symbol(s) => compare_numeric(v.Value.Text(a),b), v.Value.Object(o) => compare_numeric(v.Value.Text(a),b),
    };
}
fn compare_big(a:Int,b:v.Value)->c.Evaluation {
    return match b {
        v.Value.Text(s) => c.value(v.Value.Boolean(text.to_bigint(s).fold(fn(integer)=>a<integer,fn(unit)=>false))),
        v.Value.Undefined => compare_numeric(v.Value.BigInteger(a),b), v.Value.Null => compare_numeric(v.Value.BigInteger(a),b),
        v.Value.Boolean(x) => compare_numeric(v.Value.BigInteger(a),b), v.Value.Number(n) => compare_numeric(v.Value.BigInteger(a),b),
        v.Value.BigInteger(n) => compare_numeric(v.Value.BigInteger(a),b),
        v.Value.Symbol(s) => compare_numeric(v.Value.BigInteger(a),b), v.Value.Object(o) => compare_numeric(v.Value.BigInteger(a),b),
    };
}
fn less(a:v.Value,b:v.Value)->c.Evaluation {
    return match a {
        v.Value.Text(s) => compare_text(s,b), v.Value.BigInteger(n) => compare_big(n,b),
        v.Value.Undefined => compare_numeric(a,b), v.Value.Null => compare_numeric(a,b), v.Value.Boolean(x) => compare_numeric(a,b),
        v.Value.Number(n) => compare_numeric(a,b), v.Value.Symbol(s) => compare_numeric(a,b), v.Value.Object(o) => compare_numeric(a,b),
    };
}
fn unary_number(operation:u32,value:v.Value)->c.Evaluation {
    return match value {
        v.Value.Number(n) => if operation==3 {c.value(v.Value.Number(-n))} else {c.value(v.Value.Number(f64_from_i32(~number.int32(n))))},
        v.Value.BigInteger(n) => if operation==3 {c.value(v.Value.BigInteger(0-n))} else {c.value(v.Value.BigInteger(0-n-1))},
        v.Value.Undefined => c.failure(c.Failure.InvalidState), v.Value.Null => c.failure(c.Failure.InvalidState),
        v.Value.Boolean(b) => c.failure(c.Failure.InvalidState), v.Value.Text(s) => c.failure(c.Failure.InvalidState),
        v.Value.Symbol(s) => c.failure(c.Failure.InvalidState), v.Value.Object(o) => c.failure(c.Failure.InvalidState),
    };
}
fn unary(operation:u32,value:v.Value)->c.Evaluation {
    if operation==1 {return c.value(v.Value.Boolean(!v.truthy(value)));}
    if operation==2 {return to_number(value);}
    if operation==6 {return c.value(v.Value.Undefined);}
    if operation!=3 && operation!=4 {return c.failure(c.Failure.Capability);}
    let converted=numeric(value);
    return converted.failure.fold(fn(error)=>converted,fn(unit)=>unary_number(operation,converted.value));
}
fn binary(operation:u32,a:v.Value,b:v.Value)->c.Evaluation {
    if operation==1 {return add(a,b);}
    if operation==7 {return c.value(v.Value.Boolean(v.strict_equal(a,b)));}
    if operation==8 {return c.value(v.Value.Boolean(!v.strict_equal(a,b)));}
    if operation==9 {return less(a,b);}
    if operation==11 {return less(b,a);}
    return arithmetic(operation,a,b);
}
