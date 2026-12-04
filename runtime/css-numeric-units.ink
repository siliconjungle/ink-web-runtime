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
// The lookup depth is independent of the table length. Unknown relative units
// need to return None even when this is called under a grammar/math driver.
record ScaleEntry { unit:List<u32>, value:Scale, }
fn scale_entry(unit:List<u32>,family:u32,numerator:u32,denominator:u32)->ScaleEntry {return ScaleEntry{unit:unit,value:Scale{family:family,numerator:numerator,denominator:denominator}};}
fn scales()->List<ScaleEntry> {return [
    scale_entry([],1,1,1),scale_entry([37],2,1,1),
    scale_entry([112,120],3,1,1),scale_entry([105,110],3,96,1),
    scale_entry([99,109],3,4800,127),scale_entry([109,109],3,480,127),
    scale_entry([113],3,120,127),scale_entry([112,116],3,4,3),scale_entry([112,99],3,16,1),
    scale_entry([115],4,1,1),scale_entry([109,115],4,1,1000),
    scale_entry([100,101,103],5,1,1),scale_entry([103,114,97,100],5,9,10),
    scale_entry([116,117,114,110],5,360,1),scale_entry([114,97,100],6,1,1),
    scale_entry([104,122],7,1,1),scale_entry([107,104,122],7,1000,1),
    scale_entry([100,112,112,120],8,1,1),scale_entry([120],8,1,1),
    scale_entry([100,112,105],8,1,96),scale_entry([100,112,99,109],8,127,4800),
    scale_entry([102,114],9,1,1)
];}
fn scale_step(unit:List<u32>,entry:ScaleEntry,found:Option<Scale>)->Option<Scale> {return if entry.unit==unit {Some(entry.value)} else {found};}
fn scale(unit:List<u32>)->Option<Scale> {
    let empty:Option<Scale>=None;
    return foldl(scales(),empty,fn(entry)=>fn(found)=>scale_step(unit,entry,found));
}
