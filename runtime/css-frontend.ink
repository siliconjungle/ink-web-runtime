module Ink.Web.CSSFrontend;
import "css-lexer.ink" as lexer;
import "css-serialization.ink" as serialization;
import "css-components.ink" as components;
import "css-codepoints.ink" as chars;

// A small typed DTO bridge for frontends running an existing generic lowering
// of these same ordinary libraries. No VM/World/Machine state crosses it.
record Capture { ok:Bool, tokens:List<components.Token>, preprocessed:List<u32>, errors:u32, failure:u32, }
record Serialized { ok:Bool, text:List<u32>, failure:u32, }
fn failed(error:lexer.Failure)->Capture {
    return Capture{ok:false,tokens:[],preprocessed:[],errors:0,failure:match error {lexer.Failure.InvalidInput=>1,lexer.Failure.InvalidState=>2,lexer.Failure.Budget=>3}};
}
fn captured(state:lexer.Machine)->Capture {
    let finished=lexer.run(state);return lexer.output(finished).fold(
        fn(output)=>Capture{ok:true,tokens:output.tokens,preprocessed:finished.input,errors:output.errors,failure:0},fn(error)=>failed(error));
}
fn css_capture(input:List<u32>,legacy:Bool,max_tokens:u32)->Capture {
    let limits=lexer.Limits{..lexer.default_limits(),input:8000000,tokens:max_tokens};
    return lexer.begin(input,lexer.Profile{legacy_non_ascii:legacy},limits).fold(fn(state)=>captured(state),fn(error)=>failed(error));
}
fn css_preprocess(input:List<u32>)->List<u32> {return chars.preprocess(input);}
fn css_serialize(tokens:List<components.Token>,legacy:Bool,max_output:u32)->Serialized {
    return serialization.serialize(tokens,lexer.Profile{legacy_non_ascii:legacy},lexer.Limits{..lexer.default_limits(),input:max_output}).fold(
        fn(text)=>Serialized{ok:true,text:text,failure:0},fn(error)=>Serialized{ok:false,text:[],failure:match error {
            serialization.Failure.InvalidInput=>1,serialization.Failure.Budget=>3,serialization.Failure.Unrepresentable=>4}});
}
