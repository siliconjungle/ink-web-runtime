module Ink.Web.CSSEntries;
import "css-parser.ink" as parser;
import "css-rules.ink" as rules;
import "css-lexer.ink" as lexer;

// Strict Syntax entry points. Context grammars remain ordinary code; these
// functions do not turn a syntactic candidate into an arbitrary CSS property.
record Declaration { values:parser.Values, declaration:parser.Declaration, }
record CommaProfile { final_empty_group:Bool, }
record Group { roots:List<u32>, }
record Groups { values:parser.Values, groups:List<Group>, trailing_separator:Bool, }
record GroupMatch { group:Group, valid:Bool, }
record Splitting { groups:List<Group>, current:List<u32>, last_comma:Bool, }

fn current_comma_profile()->CommaProfile {return CommaProfile{final_empty_group:false};}
fn legacy_comma_profile()->CommaProfile {return CommaProfile{final_empty_group:true};}
fn admitted_declaration(values:parser.Values,item:parser.Declaration,grammar:fn(parser.Values,parser.Declaration)->Bool)->Result<Declaration,parser.Failure> {
    return if item.value_valid && grammar(values,item) {Ok(Declaration{values:values,declaration:item})} else {Err(parser.Failure.Syntax)};
}
fn declaration(values:parser.Values,grammar:fn(parser.Values,parser.Declaration)->Bool)->Result<Declaration,parser.Failure> {
    let count=length(values.source.tokens);let start=parser.skip_whitespace(values,0,count);
    if start>=count {return Err(parser.Failure.Syntax);}
    // A consumed value leaves its stopping semicolon in the stream. Unlike a
    // declaration list, the strict entry must reject that trailing input.
    let end=parser.end_declaration(values,start,false);
    if end<count {return Err(parser.Failure.Syntax);}
    return parser.candidate(values,start,end).fold(fn(item)=>admitted_declaration(values,item,grammar),fn(unit)=>Err(parser.Failure.Syntax));
}
fn parse_declaration(input:List<u32>,profile:lexer.Profile,limits:parser.Limits,grammar:fn(parser.Values,parser.Declaration)->Bool)->Result<Declaration,parser.Failure> {
    return parser.parse(input,profile,limits).fold(fn(values)=>declaration(values,grammar),fn(error)=>Err(error));
}
fn begin_rule(values:parser.Values,limits:parser.Limits)->Result<rules.Machine,parser.Failure> {
    let state=rules.begin(values,limits);
    if state.failure!=None {return state.failure.fold(fn(error)=>Err(error),fn(unit)=>Err(parser.Failure.InvalidState));}
    let count=length(values.source.tokens);let start=parser.skip_whitespace(values,0,count);
    if start>=count {return Err(parser.Failure.Syntax);}
    let at_rule=parser.token(values,start).kind==3;let found=rules.find_rule(values,start,count,at_rule,false);
    if !found.valid || parser.skip_whitespace(values,found.next,count)<count {return Err(parser.Failure.Syntax);}
    // Bypass stylesheet's CDO/CDC skipping. Consume exactly this first rule,
    // then the ordinary request machine parses its child contents.
    return Ok(rules.consume_rule(rules.Machine{..state,remaining:state.remaining-1},rules.frame(state),start,at_rule));
}
fn accepted_rule(sheet:rules.Sheet)->Result<rules.Sheet,parser.Failure> {
    let roots=foldl(sheet.rules,0,fn(item)=>fn(count)=>count+if item.parent==parser.missing() {1} else {0});
    return if roots==1 {Ok(sheet)} else {Err(parser.Failure.Syntax)};
}
fn rule_output(state:rules.Machine)->Result<rules.Sheet,parser.Failure> {return rules.output(state).fold(fn(sheet)=>accepted_rule(sheet),fn(error)=>Err(error));}
// Drive begin_rule with rules.run (or step/resolve), then use rule_output.
// Keeping that request boundary explicit avoids an extra higher-order closure
// layer in the frozen compiler while preserving full rule context decisions.
fn comma_step(values:parser.Values,index:u32,state:Splitting)->Splitting {
    return if parser.token(values,index).kind==18 {Splitting{groups:state.groups.concat([Group{roots:state.current}]),current:[],last_comma:true}} else {Splitting{..state,current:state.current.concat([index]),last_comma:false}};
}
fn comma_values(values:parser.Values,profile:CommaProfile,max_groups:u32)->Result<Groups,parser.Failure> {
    if max_groups==0 || max_groups>65536 {return Err(parser.Failure.InvalidInput);}
    let items=parser.roots(values,0,length(values.source.tokens));
    let state=foldl(items,Splitting{groups:[],current:[],last_comma:false},fn(index)=>fn(state)=>comma_step(values,index,state));
    let groups=if length(state.current)>0 || profile.final_empty_group {state.groups.concat([Group{roots:state.current}])} else {state.groups};
    return if length(groups)>max_groups {Err(parser.Failure.Budget)} else {Ok(Groups{values:values,groups:groups,trailing_separator:state.last_comma})};
}
fn parse_comma_values(input:List<u32>,profile:lexer.Profile,limits:parser.Limits,comma_profile:CommaProfile,max_groups:u32)->Result<Groups,parser.Failure> {
    return parser.parse(input,profile,limits).fold(fn(values)=>comma_values(values,comma_profile,max_groups),fn(error)=>Err(error));
}
fn grammar_groups(groups:Groups,grammar:fn(parser.Values,List<u32>)->Bool)->List<GroupMatch> {
    if length(parser.trim_roots(groups.values,parser.roots(groups.values,0,length(groups.values.source.tokens))))==0 {return [];}
    return groups.groups.map(fn(group)=>GroupMatch{group:group,valid:grammar(groups.values,group.roots)});
}
