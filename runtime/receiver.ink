module Ink.Web.Receiver;
import "value.ink" as v;
import "completion.ink" as c;

// This environments have stable identities, so an arrow created before super()
// observes the later binding rather than a snapshot of an uninitialized value.
record Cell { value:Option<v.Value>, function:v.Value, home:Option<u64>, arguments:List<v.Value>, }
record Allocated { cells:List<Cell>, id:u32, }
record Updated { cells:List<Cell>, failure:Option<c.Failure>, }
fn empty()->Cell {return Cell{value:None,function:v.Value.Undefined,home:None,arguments:[]};}
fn root()->List<Cell> {return [Cell{..empty(),value:Some(v.Value.Undefined)}];}
fn create(cells:List<Cell>,value:Option<v.Value>,function:v.Value,home:Option<u64>,arguments:List<v.Value>)->Allocated {
    return Allocated{cells:cells.concat([Cell{value:value,function:function,home:home,arguments:arguments}]),id:length(cells)};
}
fn get(cells:List<Cell>,id:u32)->Result<v.Value,c.Failure> {
    return if id>=length(cells) {Err(c.Failure.InvalidState)} else {
        cells.at_or(id,empty()).value.fold(fn(value)=>Ok(value),fn(unit)=>Err(c.Failure.Reference))
    };
}
fn bind(cells:List<Cell>,id:u32,value:v.Value)->Updated {
    let cell=cells.at_or(id,empty());
    return if id>=length(cells) {Updated{cells:cells,failure:Some(c.Failure.InvalidState)}} else {
        if cell.value.fold(fn(value)=>true,fn(unit)=>false) {Updated{cells:cells,failure:Some(c.Failure.Reference)}} else {
            Updated{cells:buffer(cells).set(id,Cell{..cell,value:Some(value)}).freeze(),failure:None}
        }
    };
}
