import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as api from '../index.mjs';
test('public package source and dependency boundary',()=>{for(const key of ['machinePath','valuePath','modulesPath','numberPath'])assert.ok(readFileSync(api[key],'utf8').startsWith('module Ink.Web.'));assert.throws(()=>api.runtimeFile('../machine.ink'),TypeError);});
