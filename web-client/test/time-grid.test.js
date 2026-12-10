import test from 'node:test';import assert from 'node:assert/strict';import {layoutDay,displayGroups} from '../src/time-grid.js';
const d=(day,h=0)=>new Date(2026,11,day,h),e=(uri,start,end,allDay=false)=>({uri,title:uri,start,end,allDay});
test('overlap and adjacency',()=>{const b=layoutDay([e('a',d(1,9),d(1,11)),e('b',d(1,10),d(1,12)),e('c',d(1,12),d(1,13))],d(1)).blocks;assert.deepEqual(b.map(x=>x.columns),[2,2,1]);assert.deepEqual(b.map(x=>x.lane),[0,1,0]);assert.equal(b[0].start,540);});
test('cross midnight clipping and all day',()=>{const b=layoutDay([e('night',d(0,23),d(1,2)),e('late',d(1,23),d(2,3)),e('holiday',d(1),d(2),true)],d(1));assert.equal(b.allDay.length,1);assert.equal(b.blocks[0].start,0);assert.equal(b.blocks[0].end,120);assert.equal(b.blocks[1].end,1440);});

test('visual rounding assigns lanes before drawing short appointments',()=>{const x=layoutDay([e('a',new Date(2026,11,1,9,1),new Date(2026,11,1,9,5)),e('b',new Date(2026,11,1,9,6),new Date(2026,11,1,9,10))],d(1),15).blocks;assert.deepEqual(x.map(b=>b.columns),[2,2]);});

test('dense connected intervals are summarized without losing members or altering adjacency',()=>{
 const events=[...Array.from({length:10},(_,i)=>e('dense-'+i,d(1,9),d(1,10))),e('next',d(1,10),d(1,11)),e('later',d(1,12),d(1,13))];
 const groups=displayGroups(layoutDay(events,d(1),15).blocks);
 assert.deepEqual(groups.map(g=>[g.start,g.end,g.blocks.length,g.dense]),[[540,600,10,true],[600,660,1,false],[720,780,1,false]]);
 assert.equal(new Set(groups.flatMap(g=>g.blocks.map(b=>b.event.uri))).size,12);
});
test('transitive overlaps preserve connected range while two lanes stay individual',()=>{
 const groups=displayGroups(layoutDay([e('a',d(1,9),d(1,11)),e('b',d(1,10),d(1,12)),e('c',d(1,11),d(1,13))],d(1),15).blocks);
 assert.equal(groups.length,1);assert.equal(groups[0].dense,false);assert.equal(groups[0].end,780);
});
