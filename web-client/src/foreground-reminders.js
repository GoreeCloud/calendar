import {expandRange} from './recurrence.js';
export const reminderLeadOptions=[5,10,15,30,60];
export const reminderKey=e=>e.uri+'|'+e.start?.toISOString();
export function dueReminders(events,now,dismissed,leadMinutes=10){
 if(!reminderLeadOptions.includes(leadMinutes))throw Error("Invalid reminder lead time.");
 const stop=new Date(+now+60*60000);
 return expandRange(events,now,new Date(+stop+1000)).filter(e=>!e.allDay&&e.start&&e.start>=now&&e.start<=new Date(+now+(e.reminderMinutes??leadMinutes)*60000)&&!dismissed.has(reminderKey(e))).sort((a,b)=>a.start-b.start);
}
