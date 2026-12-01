import React from 'react';
import {dueReminders,reminderKey} from './foreground-reminders.js';
export default function ForegroundReminders({events,onEvent}){
 const [enabled,setEnabled]=React.useState(false),[dismissed,setDismissed]=React.useState(()=>new Set()),[now,setNow]=React.useState(()=>new Date()),[visible,setVisible]=React.useState(document.visibilityState==='visible');
 React.useEffect(()=>{function changed(){setVisible(document.visibilityState==='visible');setNow(new Date());}document.addEventListener('visibilitychange',changed);return()=>document.removeEventListener('visibilitychange',changed);},[]);
 React.useEffect(()=>{if(!enabled||!visible)return;const timer=setInterval(()=>setNow(new Date()),30000);return()=>clearInterval(timer);},[enabled,visible]);
 const due=enabled&&visible?dueReminders(events,now,dismissed):[];
 return <section className="reminder-strip"><label><input type="checkbox" checked={enabled} onChange={e=>{setEnabled(e.target.checked);setDismissed(new Set());setNow(new Date());}}/> In-app reminders (10 min before)</label>{due.length>0&&<div role="status" className="reminder-alert"><button onClick={()=>onEvent(due[0])}>{due[0].title} · {due[0].start.toLocaleTimeString(undefined,{hour:'numeric',minute:'2-digit'})} · {due.length} upcoming</button><button aria-label="Dismiss reminder" onClick={()=>setDismissed(new Set([...dismissed,reminderKey(due[0])]))}>×</button></div>}</section>;
}
