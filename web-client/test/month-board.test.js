import test from 'node:test';import assert from 'node:assert/strict';import {layoutWeek} from '../src/month-board.js';
const e=(uid,start,end)=>({uri:uid,title:uid,start:new Date(2026,11,start),end:new Date(2026,11,end),allDay:true});
test('exclusive end and span',()=>{const b=layoutWeek([e('trip',1,4)],new Date(2026,10,29));assert.equal(b.bars[0].first,2);assert.equal(b.bars[0].last,4);assert.deepEqual(b.counts,[0,0,1,1,1,0,0]);});
test('lane collision and overflow',()=>{const b=layoutWeek([e('a',1,3),e('b',1,4),e('c',1,2),e('d',1,2)],new Date(2026,10,29));assert.equal(b.bars.length,3);assert.equal(new Set(b.bars.map(x=>x.lane)).size,3);assert.equal(b.counts[2],4);assert.equal(b.hidden[2],1);});
test('clip to week boundaries',()=>{const b=layoutWeek([e('trip',1,13)],new Date(2026,11,6));assert.equal(b.bars[0].first,0);assert.equal(b.bars[0].last,6);});
