import test from 'node:test';import assert from 'node:assert/strict';import {exportBytes} from '../src/ics-export.js';
test('exports original data exactly including private unknown properties',()=>{const raw='BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Family 🏡\r\nX-PRIVATE:preserve\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';assert.equal(new TextDecoder().decode(exportBytes({raw})),raw);});
test('invalid or oversized resource refused',()=>{assert.throws(()=>exportBytes({raw:'not a calendar'}));assert.throws(()=>exportBytes({raw:'a'.repeat(1048577)}));});
