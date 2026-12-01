import test from 'node:test';import assert from 'node:assert/strict';import {parseEvent,buildEvent} from '../src/dav.js';import {recurrence,occurrences} from '../src/recurrence.js';
function series(rule,allDay=false,extra=''){const start=allDay?new Date(2026,10,29):new Date('2026-11-29T10:00:00Z'),end=allDay?new Date(2026,10,30):new Date('2026-11-29T11:00:00Z');const raw=buildEvent({title:'Repeat',start,end,allDay},'synthetic').replace('END:VEVENT','RRULE:'+rule+'\r\n'+extra+'END:VEVENT');return parseEvent('https://example.test/a.ics','"1"',raw);}
test('daily COUNT and weekly INTERVAL',()=>{const out=occurrences(series('FREQ=DAILY;COUNT=4'),new Date('2026-12-01T00:00:00Z'),new Date('2026-12-08T00:00:00Z'));assert.deepEqual(out.map(e=>e.start.getUTCDate()),[1,2]);assert(out.every(e=>!e.editable&&e.start.getUTCHours()===10));assert.deepEqual(occurrences(series('FREQ=WEEKLY;INTERVAL=2'),new Date('2026-12-01T00:00:00Z'),new Date('2026-12-31T00:00:00Z')).map(e=>e.start.getUTCDate()),[13,27]);});
test('civil all-day and unsupported exceptions',()=>{const out=occurrences(series('FREQ=DAILY;COUNT=4',true),new Date(2026,11,1),new Date(2026,11,3));assert.deepEqual(out.map(e=>e.start.getDate()),[1,2]);assert.equal(recurrence(series('FREQ=WEEKLY;BYDAY=MO,WE')),null);assert.equal(recurrence(series('FREQ=DAILY',false,'EXDATE;TZID=America/Chicago:20261201T100000\r\n')),null);});
test('old series jumps directly to range',()=>assert.equal(occurrences(series('FREQ=DAILY'),new Date('2040-01-01T00:00:00Z'),new Date('2040-01-03T00:00:00Z')).length,2));

test('inclusive UNTIL and exclusions do not extend count',()=>{const from=new Date('2026-12-01T00:00:00Z'),to=new Date('2026-12-08T00:00:00Z');
assert.deepEqual(occurrences(series('FREQ=DAILY;UNTIL=20261203T100000Z',false,'EXDATE:20261201T100000Z,20261202T100000Z\r\n'),from,to).map(x=>x.start.getUTCDate()),[3]);
assert.deepEqual(occurrences(series('FREQ=DAILY;COUNT=4',false,'EXDATE:20261201T100000Z\r\n'),from,to).map(x=>x.start.getUTCDate()),[2]);
assert.deepEqual(occurrences(series('FREQ=DAILY;UNTIL=20261203',true,'EXDATE;VALUE=DATE:20261202\r\n'),new Date(2026,11,1),new Date(2026,11,8)).map(x=>x.start.getDate()),[1,3]);
assert.equal(recurrence(series('FREQ=DAILY;COUNT=4;UNTIL=20261203T100000Z')),null);
assert.equal(recurrence(series('FREQ=DAILY;UNTIL=20260230T100000Z')),null);
assert.equal(recurrence(series('FREQ=DAILY',false,'EXDATE:20261201\r\n')),null);
});
