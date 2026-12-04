import * as kernel from './generated/css-math.mjs';
import artifact from './generated/css-math.json' with {type:'json'};
export const cssMathIdentity=Object.freeze({format:artifact.format,source_revision:artifact.source_revision,compiler_sha256:artifact.compiler_sha256,core_sha256:artifact.core_sha256,entry_sha256:artifact.entry_sha256});
export class CSSMathError extends Error {constructor(code,message){super(message);this.name='CSSMathError';this.code=code;}}
const bases=[null,'length','angle','time','frequency','resolution','flex','percent'];
const defaults={maxTokens:65535,maxNodes:65535,maxDepth:4096,maxArguments:4096,maxSteps:1000000};
const integer=(n,max)=>Number.isInteger(n)&&n>0&&n<=max;
function fail(code){const codes=['','css-math-input','css-math-syntax','css-math-type','css-budget','css-math-unsupported'],messages=['','Invalid CSS math input/configuration','Invalid CSS math syntax','Incompatible CSS math dimensions or scalar result','CSS math resource budget exceeded','CSS math needs unsupported numeric function/substitution behavior'];throw new CSSMathError(codes[code]??codes[1],messages[code]??messages[1]);}
function text(units){let result='';for(let i=0;i<units.length;i+=4096)result+=String.fromCharCode(...units.slice(i,i+4096));return result;}
export function mathOptions(options={}){
 if(!options||typeof options!=='object'||![Object.prototype,null].includes(Object.getPrototypeOf(options)))fail(1);
 for(const key of Object.keys(options))if(!['percentageBasis',...Object.keys(defaults)].includes(key))fail(1);
 const result={percentageBasis:options.percentageBasis??null};if(!bases.includes(result.percentageBasis))fail(1);
 for(const [key,value]of Object.entries(defaults)){result[key]=options[key]===undefined?value:options[key];if(!integer(result[key],key==='maxSteps'?4294967295:65535))fail(1);}
 return result;
}
export function captureMath(source,options={}){
 const settings=mathOptions(options);if(typeof source!=='string')fail(1);if(source.length>8000000)fail(4);
 const config={basis:bases.indexOf(settings.percentageBasis),tokens:settings.maxTokens,nodes:settings.maxNodes,depth:settings.maxDepth,arguments:settings.maxArguments,steps:settings.maxSteps};
 const units=Array.from({length:source.length},(_,i)=>source.charCodeAt(i)),result=kernel.call('css_math_capture',[units,config]);if(!result.ok)fail(result.failure);
 return {graph:result.graph,tokens:result.tokens,source_indices:result.source_indices,spans:result.spans,normalized:text(result.normalized),family:result.family};
}
