module Ink.Web.IntegerText;

// Exact decimal formatting without Int division or conversion through binary64.
// Build powers of ten, then consume one decimal digit per step. A budget leaves
// an unfinished state; callers must check done rather than return partial text.
record State { remaining:Int, power:Int, powers:List<Int>, index:u32, text:List<u32>, phase:u32, done:Bool, }
fn start(value:Int)->State {
    return State{remaining:if value<0 {-value} else {value},power:1,powers:[],index:0,
        text:if value==0 {[48]} else {if value<0 {[45]} else {[]}},phase:0,done:value==0};
}
fn digit(remaining:Int,power:Int)->u32 {
    let choices:List<u32>=[0,1,2,3,4,5,6,7,8,9];
    return foldl(choices,0,fn(n)=>fn(best)=>if Int(n)*power<=remaining {n} else {best});
}
fn digits(state:State)->State {
    let power=state.powers.at_or(state.index-1,Int(1));
    let next=digit(state.remaining,power);
    return if state.index==0 {State{..state,done:true}} else {
        State{..state,remaining:state.remaining-Int(next)*power,index:state.index-1,text:state.text.concat([48+next]),done:state.index==1}
    };
}
fn step(state:State)->State {
    if state.done {return state;}
    return if state.phase==0 {
        if state.power<=state.remaining {State{..state,power:state.power*Int(10),powers:state.powers.concat([state.power])}} else {
            State{..state,phase:1,index:length(state.powers)}
        }
    } else {digits(state)};
}
fn advance(state:State,budget:u32)->State {
    return repeat_until(budget,state,fn(s)=>s.done,fn(i)=>fn(s)=>step(s));
}
