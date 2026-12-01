import {expandRange} from './recurrence.js';
export const reminderKey=e=>e.uri+'|'+e.start?.toISOString();
export function dueReminders(events,now,dismissed){
 const stop=new Date(+now+600000);
 return expandRange(events,now,new Date(+stop+1000)).filter(e=>!e.allDay&&e.start&&e.start>=now&&e.start<=stop&&!dismissed.has(reminderKey(e))).sort((a,b)=>a.start-b.start);
}
