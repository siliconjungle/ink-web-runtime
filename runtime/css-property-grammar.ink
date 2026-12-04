module Ink.Web.CSSPropertyGrammar;
import "css-value-grammar.ink" as grammar;
import "css-components.ink" as components;
import "text.ink" as text;

// CSS-wide keywords are entire values for a known supported property; they
// are not inherited into referenced property productions. Property lookup and
// actual grammar semantics remain ordinary caller-owned library operations.
fn keywords()->List<List<u32>> {return [text.code_units("initial"),text.code_units("inherit"),text.code_units("unset"),text.code_units("revert"),text.code_units("revert-layer")];}
fn wide(graph:grammar.Graph)->grammar.Graph {
    let words=keywords();let start=length(graph.nodes);
    let nodes=words.map(fn(word)=>grammar.Node{kind:1,name:word,children:[],min:0,max:0,comma:false,range:[]});
    let branches=components.range(length(words)).map(fn(index)=>start+index);
    let root=grammar.Node{kind:7,name:[],children:[graph.root].concat(branches),min:0,max:0,comma:false,range:[]};
    return grammar.Graph{nodes:graph.nodes.concat(nodes).concat([root]),root:start+length(words)};
}
