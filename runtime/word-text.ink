module Ink.Web.WordText;

// Every UInt64 has at most twenty decimal digits. Unlike arbitrary Int
// formatting, this operation has a fixed small bound and needs no suspension.
record State { remaining:u64, text:List<u32>, }
fn step(state:State)->State {
    let digit=word_narrow_u64_to_u32(rem_or(state.remaining,10,0));
    return State{remaining:quot_or(state.remaining,10,0),text:[48+digit].concat(state.text)};
}
fn render(value:u64)->List<u32> {
    return if value==0 {[48]} else {
        repeat_until(20,State{remaining:value,text:[]},fn(s)=>s.remaining==0,fn(i)=>fn(s)=>step(s)).text
    };
}
