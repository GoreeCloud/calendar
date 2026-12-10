import React from 'react';
import {dayOnly,weekStart,addDays} from './views.js';
import {layoutDay} from './time-grid.js';
import {layoutWeek} from './month-board.js';
const time=d=>d.toLocaleTimeString(undefined,{hour:'numeric',minute:'2-digit'});
export default function TimeGrid({events,day,week,threeDays=false,busy,onEvent,tone=()=>0}){
 const count=week?7:threeDays?3:1,first=week?weekStart(day):dayOnly(day);
 const days=Array.from({length:count},(_,i)=>addDays(first,i)),range=week?'timeline-week':threeDays?'timeline-three':'timeline-day';
 const [now,setNow]=React.useState(()=>new Date()),scroll=React.useRef(null);
 React.useEffect(()=>{const timer=setInterval(()=>setNow(new Date()),60000);return()=>clearInterval(timer);},[]);
 React.useEffect(()=>{if(scroll.current){const current=new Date();scroll.current.scrollTop=(dayOnly(current).getTime()===dayOnly(day).getTime()?Math.max(0,current.getHours()-1):8)*64;}},[day.getTime(),week,threeDays]);
 const allDay=layoutWeek(events.filter(e=>e.allDay),first,3,count);
 return <div className="timeline-scroll">
 <div className={'timeline timeline-date-strip '+range}><div aria-hidden="true"/>{days.map(d=><strong key={d.toISOString()}>{d.toLocaleDateString(undefined,{weekday:'short',day:'numeric'})}</strong>)}</div>
 <div className={'timeline timeline-all-day-strip '+range}><small className="all-day-label">All day</small>{allDay.bars.map(b=><button key={b.event.uri+':'+b.event.start} className={'all-day-bar all-col-'+b.first+' span-'+(b.last-b.first+1)+' all-lane-'+b.lane+' tone-'+tone(b.event)} disabled={busy} onClick={click=>onEvent(b.event,click.currentTarget)} title={b.event.title}>{b.event.title}</button>)}{allDay.hidden.some(n=>n>0)&&<small className="all-day-more">More all-day events in agenda</small>}</div>
 <div className={"timeline-vertical "+range} ref={scroll}><div className={'timeline '+range}>
 <div className="timeline-hours"><div className="timeline-hour-grid">{Array.from({length:24},(_,h)=><div key={h}>{time(new Date(2026,0,1,h))}</div>)}</div></div>
 {days.map(d=>{const {blocks}=layoutDay(events,d,15);return <div className="timeline-column" key={d.toISOString()}><div className="timeline-slots">
 {blocks.filter(b=>b.lane<8).map(b=>{const row=Math.min(95,Math.floor(b.start/15)),span=Math.max(1,Math.min(96-row,Math.ceil(b.end/15)-row));const label=b.event.title+' · '+time(b.event.start)+(b.event.end?' – '+time(b.event.end):'');return <button key={b.event.uri+':'+b.event.start} className={'time-block '+(span===1?'time-block-brief ':span===2?'time-block-compact ':'')+'time-row-'+row+' time-span-'+span+' time-cols-'+Math.min(b.columns,8)+' time-lane-'+b.lane+' tone-'+tone(b.event)} disabled={busy} onClick={click=>onEvent(b.event,click.currentTarget)} title={label} aria-label={label}><strong>{b.event.title}</strong>{span>1&&<small>{time(b.event.start)}</small>}</button>;})}
 {dayOnly(now).getTime()===dayOnly(d).getTime()&&<div aria-label="Current time" className={'time-now time-row-'+Math.floor((now.getHours()*60+now.getMinutes())/15)}/>}
 </div>{blocks.some(b=>b.lane>=8)&&<small>Dense overlaps: see agenda</small>}</div>;})}
 </div></div></div>;
}
