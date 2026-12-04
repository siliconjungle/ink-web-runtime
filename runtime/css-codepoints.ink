module Ink.Web.CSSCodepoints;

// UTF-16 is the web-facing transport. Cursor movement follows Unicode scalar
// values after preprocessing; decoded escapes are encoded back into UTF-16.
record Point { value:u32, width:u32, }
record Filtering { cursor:u32, output:List<u32>, }
fn eof()->u32 {return 4294967295;}
fn high(value:u32)->Bool {return value>=55296 && value<=56319;}
fn low(value:u32)->Bool {return value>=56320 && value<=57343;}
fn scalar(value:u32)->Bool {return value<=1114111 && !high(value) && !low(value);}
fn point(input:List<u32>,cursor:u32)->Point {
    let value=input.at_or(cursor,eof());let next=input.at_or(cursor+1,eof());
    return if high(value) && low(next) {Point{value:65536+(value-55296)*1024+next-56320,width:2}} else {Point{value:value,width:1}};
}
fn encode(value:u32)->List<u32> {
    return if !scalar(value) || value==0 {[65533]} else {if value<65536 {[value]} else {
        [55296+wrapping_shr(value-65536,10),56320+((value-65536)&1023)]
    }};
}
fn filter_step(input:List<u32>,state:Filtering)->Filtering {
    let value=input.at_or(state.cursor,0);let next=input.at_or(state.cursor+1,eof());
    if value==13 {return Filtering{cursor:state.cursor+if next==10 {2} else {1},output:state.output.concat([10])};}
    if value==12 {return Filtering{cursor:state.cursor+1,output:state.output.concat([10])};}
    if high(value) && low(next) {return Filtering{cursor:state.cursor+2,output:state.output.concat([value,next])};}
    return Filtering{cursor:state.cursor+1,output:state.output.concat(if value==0 || high(value) || low(value) {[65533]} else {[value]})};
}
fn preprocess(input:List<u32>)->List<u32> {
    return repeat_until(length(input),Filtering{cursor:0,output:[]},fn(state)=>state.cursor>=length(input),fn(index)=>fn(state)=>filter_step(input,state)).output;
}
fn whitespace(value:u32)->Bool {return value==9 || value==10 || value==32;}
fn digit(value:u32)->Bool {return value>=48 && value<=57;}
fn hex(value:u32)->u32 {return if digit(value) {value-48} else {if value>=65 && value<=70 {value-55} else {if value>=97 && value<=102 {value-87} else {16}}};}
fn non_printable(value:u32)->Bool {return value<=8 || value==11 || value>=14 && value<=31 || value==127;}
fn non_ascii(value:u32,legacy:Bool)->Bool {
    return if legacy {value>=128 && value<=1114111} else {
        value==183 || value>=192 && value<=214 || value>=216 && value<=246 || value>=248 && value<=893 || value>=895 && value<=8191 ||
        value==8204 || value==8205 || value==8255 || value==8256 || value>=8304 && value<=8591 || value>=11264 && value<=12271 ||
        value>=12289 && value<=55295 || value>=63744 && value<=64975 || value>=65008 && value<=65533 || value>=65536 && value<=1114111
    };
}
fn name_start(value:u32,legacy:Bool)->Bool {return value==95 || value>=65 && value<=90 || value>=97 && value<=122 || non_ascii(value,legacy);}
fn name(value:u32,legacy:Bool)->Bool {return name_start(value,legacy) || digit(value) || value==45;}
fn escape(first:u32,second:u32)->Bool {return first==92 && second!=10;}
fn identifier(a:u32,b:u32,c:u32,legacy:Bool)->Bool {
    return if a==45 {name_start(b,legacy) || b==45 || escape(b,c)} else {name_start(a,legacy) || escape(a,b)};
}
fn number(a:u32,b:u32,c:u32)->Bool {return digit(a) || a==46 && digit(b) || (a==43 || a==45) && (digit(b) || b==46 && digit(c));}
