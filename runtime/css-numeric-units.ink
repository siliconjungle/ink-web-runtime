module Ink.Web.CSSNumericUnits;
import "css-components.ink" as components;
import "text.ink" as text;
record Scale { family:u32, numerator:u32, denominator:u32, }
fn word(value:List<u32>,choices:List<List<u32>>)->Bool {return foldl(choices,false,fn(choice)=>fn(found)=>found || value==choice);}
fn viewport_unit(value:List<u32>)->Bool {
    let prefix=value.at_or(0,0);let rest=if prefix==115 || prefix==108 || prefix==100 {value.drop(1)} else {value};
    return word(rest,[text.code_units("vw"),text.code_units("vh"),text.code_units("vi"),text.code_units("vb"),text.code_units("vmin"),text.code_units("vmax")]) || word(value,[text.code_units("cqw"),text.code_units("cqh"),text.code_units("cqi"),text.code_units("cqb"),text.code_units("cqmin"),text.code_units("cqmax")]);
}
fn length_unit(value:List<u32>)->Bool {return word(value,[text.code_units("px"),text.code_units("cm"),text.code_units("mm"),text.code_units("q"),text.code_units("in"),text.code_units("pt"),text.code_units("pc"),text.code_units("em"),text.code_units("ex"),text.code_units("cap"),text.code_units("ch"),text.code_units("ic"),text.code_units("lh"),text.code_units("rem"),text.code_units("rex"),text.code_units("rcap"),text.code_units("rch"),text.code_units("ric"),text.code_units("rlh")]) || viewport_unit(value);}
fn dimension_unit(name:List<u32>,unit:List<u32>)->Option<Bool> {
    if name==text.code_units("length") || name==text.code_units("length-percentage") {return Some(length_unit(unit));}
    if name==text.code_units("angle") {return Some(word(unit,[text.code_units("deg"),text.code_units("grad"),text.code_units("rad"),text.code_units("turn")]));}
    if name==text.code_units("time") {return Some(word(unit,[text.code_units("s"),text.code_units("ms")]));}
    if name==text.code_units("frequency") {return Some(word(unit,[text.code_units("hz"),text.code_units("khz")]));}
    if name==text.code_units("resolution") {return Some(word(unit,[text.code_units("dpi"),text.code_units("dpcm"),text.code_units("dppx"),text.code_units("x")]));}
    if name==text.code_units("flex") {return Some(unit==text.code_units("fr"));}
    return None;
}
fn scaled(family:u32,numerator:u32,denominator:u32)->Option<Scale> {return Some(Scale{family:family,numerator:numerator,denominator:denominator});}
fn scale(unit:List<u32>)->Option<Scale> {
    if length(unit)==0 {return scaled(1,1,1);}
    if unit==[37] {return scaled(2,1,1);}
    if unit==text.code_units("px") {return scaled(3,1,1);}
    if unit==text.code_units("in") {return scaled(3,96,1);}
    if unit==text.code_units("cm") {return scaled(3,4800,127);}
    if unit==text.code_units("mm") {return scaled(3,480,127);}
    if unit==text.code_units("q") {return scaled(3,120,127);}
    if unit==text.code_units("pt") {return scaled(3,4,3);}
    if unit==text.code_units("pc") {return scaled(3,16,1);}
    if unit==text.code_units("s") {return scaled(4,1,1);}
    if unit==text.code_units("ms") {return scaled(4,1,1000);}
    if unit==text.code_units("deg") {return scaled(5,1,1);}
    if unit==text.code_units("grad") {return scaled(5,9,10);}
    if unit==text.code_units("turn") {return scaled(5,360,1);}
    if unit==text.code_units("rad") {return scaled(6,1,1);}
    if unit==text.code_units("hz") {return scaled(7,1,1);}
    if unit==text.code_units("khz") {return scaled(7,1000,1);}
    if unit==text.code_units("dppx") || unit==text.code_units("x") {return scaled(8,1,1);}
    if unit==text.code_units("dpi") {return scaled(8,1,96);}
    if unit==text.code_units("dpcm") {return scaled(8,127,4800);}
    return if unit==text.code_units("fr") {scaled(9,1,1)} else {None};
}
