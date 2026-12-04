module Ink.Web.CSSNumericRange;
import "css-numeric-units.ink" as units;
import "css-components.ink" as components;
import "css-lexer.ink" as lexer;
import "text.ink" as text;

// Literal comparisons use decimal digits and an arbitrary-precision exponent;
// no floating-point rounding occurs for rational unit conversions. Cross-radian
// comparisons have an explicit finite binary64 fallback. Math functions remain
// a separate typed calculation path, with deferred clamping/rounding.
record Limits { characters:u32, work:u64, }
record Decimal { negative:Bool, digits:List<u32>, power:Int, }
record Scalar { decimal:Decimal, spelling:List<u32>, unit:List<u32>, kind:u32, integer:Bool, }
record Bound { infinite:Bool, scalar:Scalar, }
record Range { lower:Bound, upper:Bound, legacy:Bool, }
record Order { value:u32, method:u32, }
record Outcome { accepted:Bool, method:u32, }
record Multiplying { digits:List<u32>, carry:u32, }
enum Failure { InvalidInput, InvalidRange, Budget, Context, Unsupported, }
fn default_limits()->Limits {return Limits{characters:4096,work:100000000};}
fn zero()->Decimal {return Decimal{negative:false,digits:[],power:0};}
fn empty_scalar()->Scalar {return Scalar{decimal:zero(),spelling:[],unit:[],kind:10,integer:true};}
fn digit(unit:u32)->Bool {return unit>=48 && unit<=57;}
fn trim_zero(digits:List<u32>)->List<u32> {let start:u32=repeat_until(length(digits),0,fn(start)=>digits.at_or(start,1)!=0,fn(index)=>fn(start)=>start+1);return digits.drop(start);}
fn exponent(value:List<u32>)->Int {let start=text.signed_start(value,0);let number=foldl(value.drop(start),Int(0),fn(unit)=>fn(number)=>number*Int(10)+Int(unit-48));return if value.at_or(0,0)==45 {0-number} else {number};}
fn decimal(value:List<u32>,limits:Limits)->Result<Decimal,Failure> {
    if limits.characters==0 || limits.characters>65535 {return Err(Failure.InvalidInput);}
    let size=length(value);let wide=word_widen_u32_to_u64(size);
    if size>limits.characters || wide*wide*8>limits.work {return Err(Failure.Budget);}
    if !text.valid_decimal(value) {return Err(Failure.InvalidInput);}
    let stop:u32=repeat_until(size,0,fn(index)=>value.at_or(index,0)==69 || value.at_or(index,0)==101,fn(index)=>fn(cursor)=>cursor+1);
    let mantissa=value.take(stop);let dot:u32=repeat_until(length(mantissa),0,fn(index)=>mantissa.at_or(index,0)==46,fn(index)=>fn(cursor)=>cursor+1);
    let fraction=if dot<length(mantissa) {length(mantissa)-dot-1} else {0};
    let digits=trim_zero(foldl(mantissa,[],fn(unit)=>fn(result)=>if digit(unit) {result.concat([unit-48])} else {result}));
    return Ok(if length(digits)==0 {zero()} else {Decimal{negative:value.at_or(0,0)==45,digits:digits,power:if stop<size {exponent(value.drop(stop+1))-Int(fraction)} else {0-Int(fraction)}}});
}
fn magnitude(a:Decimal,b:Decimal)->u32 {
    if length(a.digits)==0 || length(b.digits)==0 {return if length(a.digits)==length(b.digits) {1} else {if length(a.digits)==0 {0} else {2}};}
    let first=a.power+Int(length(a.digits));let second=b.power+Int(length(b.digits));
    if first!=second {return if first<second {0} else {2};}
    let count=if length(a.digits)>length(b.digits) {length(a.digits)} else {length(b.digits)};
    let index:u32=repeat_until(count,0,fn(index)=>a.digits.at_or(index,0)!=b.digits.at_or(index,0),fn(index)=>fn(cursor)=>cursor+1);
    return if index==count {1} else {if a.digits.at_or(index,0)<b.digits.at_or(index,0) {0} else {2}};
}
fn compare(a:Decimal,b:Decimal)->u32 {let order=magnitude(a,b);return if a.negative!=b.negative {if a.negative {0} else {2}} else {if a.negative {2-order} else {order}};}
fn multiply_step(digits:List<u32>,factor:u32,index:u32,state:Multiplying)->Multiplying {
    let number=digits.at_or(length(digits)-index-1,0)*factor+state.carry;
    return Multiplying{digits:[rem_or(number,10,0)].concat(state.digits),carry:quot_or(number,10,0)};
}
fn multiply(value:Decimal,factor:u32)->Decimal {
    if factor==0 {return zero();}
    let state=foldl(components.range(length(value.digits)),Multiplying{digits:[],carry:0},fn(index)=>fn(state)=>multiply_step(value.digits,factor,index,state));
    let complete=repeat_until(8,state,fn(state)=>state.carry==0,fn(index)=>fn(state)=>Multiplying{digits:[rem_or(state.carry,10,0)].concat(state.digits),carry:quot_or(state.carry,10,0)});
    return Decimal{..value,digits:trim_zero(complete.digits)};
}
fn scalar_token(token:components.Token,limits:Limits)->Result<Scalar,Failure> {
    if token.kind!=10 && token.kind!=11 && token.kind!=12 {return Err(Failure.InvalidInput);}
    return decimal(token.number,limits).fold(fn(number)=>Ok(Scalar{decimal:number,spelling:token.number,kind:token.kind,integer:token.flags==1,unit:if token.kind==11 {[37]} else {if token.kind==12 {components.lower(token.value)} else {[]}}}),fn(error)=>Err(error));
}
fn parsed_scalar(output:lexer.Output,limits:Limits)->Result<Scalar,Failure> {let tokens=components.trim(output.tokens);return if length(tokens)==1 {scalar_token(tokens.at_or(0,components.empty_token()),limits)} else {Err(Failure.InvalidInput)};}
fn scalar(value:List<u32>,limits:Limits)->Result<Scalar,Failure> {
    if length(value)>limits.characters {return Err(Failure.Budget);}
    return lexer.tokenize(value,lexer.current_profile(),lexer.default_limits()).fold(fn(output)=>parsed_scalar(output,limits),fn(error)=>Err(Failure.InvalidInput));
}
fn same_scale(a:Scalar,b:Scalar,left:units.Scale,right:units.Scale)->Result<Order,Failure> {return if left.family==right.family {Ok(Order{value:compare(multiply(a.decimal,left.numerator*right.denominator),multiply(b.decimal,right.numerator*left.denominator)),method:0})} else {radians(a,b,left,right)};}
fn radians(a:Scalar,b:Scalar,left:units.Scale,right:units.Scale)->Result<Order,Failure> {
    if !((left.family==5 || left.family==6) && (right.family==5 || right.family==6)) {return Err(Failure.Context);}
    let first=text.to_number(a.spelling)*if left.family==6 {180f64/3.141592653589793f64} else {f64_from_u32(left.numerator)/f64_from_u32(left.denominator)};
    let second=text.to_number(b.spelling)*if right.family==6 {180f64/3.141592653589793f64} else {f64_from_u32(right.numerator)/f64_from_u32(right.denominator)};
    return if is_finite(first) && is_finite(second) {Ok(Order{value:if first<second {0} else {if first>second {2} else {1}},method:1})} else {Err(Failure.Unsupported)};
}
fn compare_scalar(a:Scalar,b:Scalar)->Result<Order,Failure> {
    if a.unit==b.unit || length(a.decimal.digits)==0 || length(b.decimal.digits)==0 {return Ok(Order{value:compare(a.decimal,b.decimal),method:0});}
    // Resolve each finite unit-table lookup before entering result callbacks.
    // This keeps late table entries within the reference nesting limit when
    // the comparison is called through the calculation/grammar boundary.
    let first=units.scale(a.unit);let second=units.scale(b.unit);
    return first.fold(fn(left)=>second.fold(fn(right)=>same_scale(a,b,left,right),fn(unit)=>Err(Failure.Context)),fn(unit)=>Err(Failure.Context));
}
fn find(value:List<u32>,needle:List<u32>)->u32 {return repeat_until(length(value),0,fn(index)=>value.drop(index).take(length(needle))==needle,fn(index)=>fn(cursor)=>cursor+1);}
// Canonical definition bounds have an ASCII number/unit spelling. A direct
// single-token read avoids nesting a second complete tokenization machine in
// the caller's grammar loop. All other spellings keep the full lexer path.
fn bound_ascii(unit:u32)->Bool {return unit==37 || unit==43 || unit==45 || unit==46 || unit>=48 && unit<=57 || unit>=65 && unit<=90 || unit>=97 && unit<=122;}
fn bound_scalar(value:List<u32>,limits:Limits)->Result<Scalar,Failure> {
    if length(value)>limits.characters {return Err(Failure.Budget);}
    if length(value)>0 && foldl(value,true,fn(unit)=>fn(ok)=>ok && bound_ascii(unit)) {
        let next=lexer.next(value,0,lexer.current_profile());
        if next.cursor==length(value) && (next.token.kind==10 || next.token.kind==11 || next.token.kind==12) {return scalar_token(next.token,limits);}
    }
    return scalar(value,limits);
}
fn bound(value:List<u32>,lower:Bool,limits:Limits)->Result<Bound,Failure> {
    let trimmed=text.trim(value);
    if lower && trimmed==[45,8734] || !lower && trimmed==[8734] {return Ok(Bound{infinite:true,scalar:empty_scalar()});}
    return bound_scalar(trimmed,limits).fold(fn(value)=>Ok(Bound{infinite:false,scalar:value}),fn(error)=>Err(error));
}
fn combine(lower:Bound,upper:List<u32>,legacy:Bool,limits:Limits)->Result<Range,Failure> {return bound(upper,false,limits).fold(fn(upper)=>Ok(Range{lower:lower,upper:upper,legacy:legacy}),fn(error)=>Err(error));}
fn bracket(value:List<u32>,limits:Limits)->Result<Range,Failure> {
    if length(value)<5 || value.at_or(0,0)!=91 || value.at_or(length(value)-1,0)!=93 {return Err(Failure.InvalidRange);}
    let inner=value.drop(1).take(length(value)-2);let comma=find(inner,[44]);
    if comma>=length(inner) {return Err(Failure.InvalidRange);}
    return bound(inner.take(comma),true,limits).fold(fn(lower)=>combine(lower,inner.drop(comma+1),false,limits),fn(error)=>Err(error));
}
fn legacy_bound(value:List<u32>,lower:Bool)->List<u32> {
    if value==text.code_units("null") {return if lower {[45,8734]} else {[8734]};}
    return if length(value)>=2 && value.at_or(0,0)==34 && value.at_or(length(value)-1,0)==34 {value.drop(1).take(length(value)-2)} else {value};
}
fn legacy(value:List<u32>,limits:Limits)->Result<Range,Failure> {
    let prefix=text.code_units("{\"type\":\"Range\",\"min\":");let middle=text.code_units(",\"max\":");let at=find(value,middle);
    if value.take(length(prefix))!=prefix || at>=length(value) || value.at_or(length(value)-1,0)!=125 {return Err(Failure.InvalidRange);}
    let lower=legacy_bound(value.drop(length(prefix)).take(at-length(prefix)),true);let upper=legacy_bound(value.drop(at+length(middle)).take(length(value)-at-length(middle)-1),false);
    return bound(lower,true,limits).fold(fn(lower)=>combine(lower,upper,true,limits),fn(error)=>Err(error));
}
fn parse(value:List<u32>,limits:Limits)->Result<Range,Failure> {return if length(value)>limits.characters {Err(Failure.Budget)} else {if value.at_or(0,0)==91 {bracket(value,limits)} else {legacy(value,limits)}};}
fn normalize_bound(name:List<u32>,bound:Bound)->Result<Bound,Failure> {
    if bound.infinite {return Ok(bound);}
    let scalar=bound.scalar;
    if name==text.code_units("number") || name==text.code_units("integer") {return if length(scalar.unit)==0 {Ok(bound)} else {Err(Failure.InvalidRange)};}
    if name==text.code_units("percentage") && length(scalar.unit)==0 {return Ok(Bound{..bound,scalar:Scalar{..scalar,unit:[37],kind:11}});}
    if length(scalar.unit)==0 && length(scalar.decimal.digits)==0 {return Ok(bound);}
    if (name==text.code_units("percentage") || name==text.code_units("length-percentage")) && scalar.unit==[37] {return Ok(bound);}
    return units.dimension_unit(name,scalar.unit).fold(fn(valid)=>if valid {Ok(bound)} else {Err(Failure.InvalidRange)},fn(unit)=>Err(Failure.Unsupported));
}
fn upper_ok(value:Scalar,upper:Bound,method:u32)->Result<Outcome,Failure> {return if upper.infinite {Ok(Outcome{accepted:true,method:method})} else {compare_scalar(value,upper.scalar).fold(fn(order)=>Ok(Outcome{accepted:order.value!=2,method:if method>order.method {method} else {order.method}}),fn(error)=>Err(error))};}
fn lower_ok(value:Scalar,range:Range)->Result<Outcome,Failure> {
    return if range.lower.infinite {upper_ok(value,range.upper,0)} else {compare_scalar(value,range.lower.scalar).fold(fn(order)=>if order.value==0 {Ok(Outcome{accepted:false,method:order.method})} else {upper_ok(value,range.upper,order.method)},fn(error)=>Err(error))};
}
fn checked_range(value:Scalar,lower:Bound,upper:Bound)->Result<Outcome,Failure> {
    let range=Range{lower:lower,upper:upper,legacy:false};
    if lower.infinite || upper.infinite {return lower_ok(value,range);}
    return compare_scalar(lower.scalar,upper.scalar).fold(fn(order)=>if order.value==2 {Err(Failure.InvalidRange)} else {lower_ok(value,range)},fn(error)=>Err(error));
}
fn scalar_type(name:List<u32>,value:Scalar)->Option<Bool> {
    if name==text.code_units("number") {return Some(value.kind==10);}
    if name==text.code_units("integer") {return Some(value.kind==10 && value.integer);}
    if name==text.code_units("zero") {return Some(value.kind==10 && length(value.decimal.digits)==0);}
    if name==text.code_units("percentage") {return Some(value.kind==11);}
    if name==text.code_units("dimension") {return Some(value.kind==12);}
    if name==text.code_units("resolution") && value.decimal.negative {return Some(false);}
    if name==text.code_units("length-percentage") && value.kind==11 {return Some(true);}
    return units.dimension_unit(name,value.unit).fold(fn(valid)=>Some(value.kind==12 && valid || (name==text.code_units("length") || name==text.code_units("length-percentage")) && value.kind==10 && length(value.decimal.digits)==0),fn(unit)=>None);
}
fn check_bounds(name:List<u32>,value:Scalar,range:Range)->Result<Outcome,Failure> {return normalize_bound(name,range.lower).fold(fn(lower)=>normalize_bound(name,range.upper).fold(fn(upper)=>checked_range(value,lower,upper),fn(error)=>Err(error)),fn(error)=>Err(error));}
fn check(name:List<u32>,value:Scalar,range:Range)->Result<Outcome,Failure> {return scalar_type(name,value).fold(fn(valid)=>if valid {check_bounds(name,value,range)} else {Ok(Outcome{accepted:false,method:0})},fn(unit)=>Err(Failure.Unsupported));}
fn matches(name:List<u32>,token:components.Token,range:List<u32>,limits:Limits)->Result<Outcome,Failure> {return scalar_token(token,limits).fold(fn(value)=>parse(range,limits).fold(fn(range)=>check(name,value,range),fn(error)=>Err(error)),fn(error)=>Err(error));}
