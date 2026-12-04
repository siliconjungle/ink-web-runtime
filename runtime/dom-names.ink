module Ink.Web.DOMNames;
import "dom-error.ink" as errors;
import "text.ink" as text;

// Current DOM name-validation algorithms, not historical XML Name/QName
// validation. Inputs are DOM strings represented as UTF-16 code units.
record Qualified { namespace:Option<List<u32>>, prefix:Option<List<u32>>, local:List<u32>, }
record Colon { index:u32, found:Option<u32>, }
fn ascii_whitespace(unit:u32)->Bool {return unit==9 || unit==10 || unit==12 || unit==13 || unit==32;}
fn forbidden(unit:u32,attribute:Bool)->Bool {
    return ascii_whitespace(unit) || unit==0 || unit==47 || unit==62 || attribute && unit==61;
}
fn valid_name(name:List<u32>,attribute:Bool)->Bool {
    return length(name)>0 && foldl(name,true,fn(unit)=>fn(valid)=>valid && !forbidden(unit,attribute));
}
fn lowercase(name:List<u32>)->List<u32> {return name.map(fn(unit)=>if unit>=65 && unit<=90 {unit+32} else {unit});}
fn namespace(value:Option<List<u32>>)->Option<List<u32>> {
    return value.fold(fn(value)=>if length(value)==0 {None} else {Some(value)},fn(unit)=>None);
}
fn colon_step(name:List<u32>,search:Colon)->Colon {
    return Colon{index:search.index+1,found:if name.at_or(search.index,0)==58 {Some(search.index)} else {None}};
}
fn extract(input:Option<List<u32>>,name:List<u32>)->Result<Qualified,errors.Error> {
    let ns=namespace(input);
    let split=repeat_until(length(name),Colon{index:0,found:None},fn(search)=>search.found!=None,fn(index)=>fn(search)=>colon_step(name,search)).found;
    let prefix:Option<List<u32>>=split.fold(fn(index)=>Some(name.take(index)),fn(unit)=>None);
    let local=split.fold(fn(index)=>name.drop(index+1),fn(unit)=>name);
    if !prefix.fold(fn(value)=>valid_name(value,false),fn(unit)=>true) || !valid_name(local,true) {return Err(errors.Error.InvalidCharacter);}
    if prefix!=None && ns==None {return Err(errors.Error.Namespace);}
    if prefix==Some([120,109,108]) && ns!=Some(text.code_units("http://www.w3.org/XML/1998/namespace")) {return Err(errors.Error.Namespace);}
    let xmlns=name==[120,109,108,110,115] || prefix==Some([120,109,108,110,115]);
    let xmlns_namespace=ns==Some(text.code_units("http://www.w3.org/2000/xmlns/"));
    return if xmlns!=xmlns_namespace {Err(errors.Error.Namespace)} else {Ok(Qualified{namespace:ns,prefix:prefix,local:local})};
}
