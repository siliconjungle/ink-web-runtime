import {fileURLToPath} from 'node:url';

// The published repository contains these ordinary Ink sources directly.
// The local workspace uses a source-directory link to the same authored files.
export function runtimeFile(name) {
  if(!/^[a-z][a-z-]*\.ink$/.test(name))throw new TypeError('Expected an Ink runtime source basename');
  return fileURLToPath(new URL('./runtime/'+name,import.meta.url));
}
export const machinePath=runtimeFile('machine.ink');
export const valuePath=runtimeFile('value.ink');
export const modulesPath=runtimeFile('modules.ink');
export const numberPath=runtimeFile('number.ink');
