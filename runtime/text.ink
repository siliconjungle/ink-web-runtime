module Ink.Web.Text;
import "std:binary64_decimal" as decimal;

record Bounds { start:u32, end:u32, }
record Scan { index:u32, count:u32, }
record IntegerScan { value:Int, valid:Bool, }

fn whitespace(unit:u32)->Bool {
    return unit==9 || unit==10 || unit==11 || unit==12 || unit==13 || unit==32 || unit==160 || unit==5760 ||
        (unit>=8192 && unit<=8202) || unit==8232 || unit==8233 || unit==8239 || unit==8287 || unit==12288 || unit==65279;
}
fn trim(value:List<u32>)->List<u32> {
    let start:u32=repeat_until(length(value),0,fn(index)=>index>=length(value) || !whitespace(value.at_or(index,0)),
        fn(i)=>fn(index)=>index+1);
    let end=repeat_until(length(value),length(value),fn(index)=>index<=start || !whitespace(value.at_or(index-1,0)),
        fn(i)=>fn(index)=>index-1);
    return value.drop(start).take(end-start);
}
fn digit(unit:u32)->u32 {
    return if unit>=48 && unit<=57 {unit-48} else {
        if unit>=65 && unit<=70 {unit-55} else {if unit>=97 && unit<=102 {unit-87} else {4294967295}}
    };
}
fn digits(value:List<u32>,start:u32)->Scan {
    return repeat_until(length(value),Scan{index:start,count:0},
        fn(state)=>state.index>=length(value) || digit(value.at_or(state.index,4294967295))>=10,
        fn(index)=>fn(state)=>Scan{index:state.index+1,count:state.count+1});
}
fn signed_start(value:List<u32>,start:u32)->u32 {
    let unit=value.at_or(start,4294967295);
    return if unit==43 || unit==45 {start+1} else {start};
}
fn valid_decimal(value:List<u32>)->Bool {
    let start=signed_start(value,0);
    let whole=digits(value,start);
    let fraction=if value.at_or(whole.index,4294967295)==46 {digits(value,whole.index+1)} else {Scan{index:whole.index,count:0}};
    let marker=value.at_or(fraction.index,4294967295);
    let exponent=marker==69 || marker==101;
    let last=if exponent {digits(value,signed_start(value,fraction.index+1))} else {Scan{index:fraction.index,count:1}};
    return whole.count+fraction.count>0 && last.count>0 && last.index==length(value);
}
fn ascii(value:List<u32>)->String {
    return foldl(value,"",fn(unit)=>fn(text)=>string_concat(text,
        string_slice("0123456789+-.eE",if unit>=48 && unit<=57 {unit-48} else {
            if unit==43 {10} else {if unit==45 {11} else {if unit==46 {12} else {if unit==101 {13} else {14}}}}
        },if unit>=48 && unit<=57 {unit-47} else {
            if unit==43 {11} else {if unit==45 {12} else {if unit==46 {13} else {if unit==101 {14} else {15}}}}
        }).fold(fn(character)=>character,fn(empty)=>"")));
}
fn code_units(value:String)->List<u32> {
    // Used only for ASCII numeric tokens from the decimal formatter.
    return repeat_until(string_byte_len(value),list(),fn(output)=>false,
        fn(index)=>fn(output)=>output.concat([string_byte_at(value,index).fold(fn(unit)=>unit,fn(empty)=>0)]));
}
fn infinity()->f64 { return f64_from_bits(9218868437227405312); }
fn nan()->f64 { return f64_from_bits(9221120237041090560); }
fn base(value:List<u32>)->u32 {
    let prefix=value.at_or(1,0);
    return if value.at_or(0,1)!=48 {0} else {
        if prefix==120 || prefix==88 {16} else {if prefix==111 || prefix==79 {8} else {if prefix==98 || prefix==66 {2} else {0}}}
    };
}
fn radix_step(base:u32,unit:u32,state:IntegerScan)->IntegerScan {
    let digit=digit(unit);
    return IntegerScan{value:if state.valid && digit<base {state.value*Int(base)+Int(digit)} else {state.value},valid:state.valid && digit<base};
}
fn from_radix(value:List<u32>,base:u32)->f64 {
    let scan=foldl(value.drop(2),IntegerScan{value:0,valid:length(value)>2},fn(unit)=>fn(state)=>radix_step(base,unit,state));
    return if scan.valid {f64_from_int(scan.value)} else {nan()};
}
fn to_bigint(input:List<u32>)->Option<Int> {
    let value=trim(input);
    let radix=base(value);
    let start=if radix==0 {signed_start(value,0)} else {2};
    let base=if radix==0 {10} else {radix};
    let scan=foldl(value.drop(start),IntegerScan{value:0,valid:length(value)==0 || length(value)>start},
        fn(unit)=>fn(state)=>radix_step(base,unit,state));
    return if scan.valid {Some(if radix==0 && value.at_or(0,0)==45 {0-scan.value} else {scan.value})} else {None};
}
fn to_number(input:List<u32>)->f64 {
    let value=trim(input);
    if length(value)==0 {return 0f64;}
    if value==[73,110,102,105,110,105,116,121] || value==[43,73,110,102,105,110,105,116,121] {return infinity();}
    if value==[45,73,110,102,105,110,105,116,121] {return -infinity();}
    let radix=base(value);
    if radix!=0 {return from_radix(value,radix);}
    return if valid_decimal(value) {
        f64_from_decimal(ascii(value)).fold(fn(number)=>number,fn(unit)=>
            if value.at_or(0,0)==45 {-infinity()} else {infinity()})
    } else {nan()};
}
fn from_number(value:f64)->List<u32> {
    if is_nan(value) {return [78,97,78];}
    if value==infinity() {return [73,110,102,105,110,105,116,121];}
    if value==-infinity() {return [45,73,110,102,105,110,105,116,121];}
    return code_units(decimal.finite(value).fold(fn(text)=>text,fn(unit)=>""));
}

record Lexical { index:u32, order:i32, }
fn lexical_step(a:List<u32>,b:List<u32>,state:Lexical)->Lexical {
    let x=a.at_or(state.index,0);
    let y=b.at_or(state.index,0);
    return Lexical{index:state.index+1,order:if x<y {-1} else {if x>y {1} else {0}}};
}
fn less(a:List<u32>,b:List<u32>)->Bool {
    let n=if length(a)<length(b) {length(a)} else {length(b)};
    let state=repeat_until(n,Lexical{index:0,order:0},fn(state)=>state.order!=0,
        fn(index)=>fn(state)=>lexical_step(a,b,state));
    return state.order<0 || (state.order==0 && length(a)<length(b));
}
