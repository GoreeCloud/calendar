import React,{useState,useRef} from 'react';
import {createRoot} from 'react-dom/client';
import {CalDav,dateKey,dateInput} from './dav.js';
import './tokens.css';
import MonthBoard from './MonthBoard.jsx';
import {loadVisible,ownerOf,calendarTone,collectionTone,calendarToneNames} from './calendar-overlay.js';
import TimeGrid from './TimeGrid.jsx';
import ForegroundReminders from './ForegroundReminders.jsx';
import {parseImport,maxImportBytes} from './ics-import.js';
import {downloadResource} from './ics-export.js';
import './style.css';
import {expandRange} from './recurrence.js';
import {dayOnly,addDays,weekStart,overlaps,occurs,viewEvents,stepDate} from './views.js';
const fmtDate=d=>d.toLocaleDateString(undefined,{dateStyle:'full'});
const fmtTime=d=>d.toLocaleTimeString(undefined,{hour:'numeric',minute:'2-digit'});
function App(){
 const [client,setClient]=useState(null),[calendars,setCalendars]=useState([]),[selected,setSelected]=useState(null),[events,setEvents]=useState([]),[day,setDay]=useState(dayOnly(new Date())),[view,setView]=useState("Month"),[search,setSearch]=useState(""),[busy,setBusy]=useState(false),[error,setError]=useState(''),[editing,setEditing]=useState(null),[managing,setManaging]=useState(null),[autoSync,setAutoSync]=useState(false),[lastSync,setLastSync]=useState(null),[visible,setVisible]=useState([]),[details,setDetails]=useState(null),[settingsOpen,setSettingsOpen]=useState(false),[lastCalendarView,setLastCalendarView]=useState("Month"),[colorOverrides,setColorOverrides]=useState(()=>new Map());
 const locked=useRef(false);
 const destination=settingsOpen?'Settings':view==='Agenda'?'Agenda':view==='Schedule'?'Upcoming':'Calendar';
 function navigate(next){setSettingsOpen(next==='Settings');setSearch('');if(next==='Calendar')setView(lastCalendarView);if(next==='Agenda')setView('Agenda');if(next==='Upcoming')setView('Schedule');}

 function acceptEvents(list){setEvents(list);setLastSync(new Date());}
 React.useEffect(()=>{
   if(!autoSync||!client||!selected||editing||managing||details)return;
   const timer=setInterval(()=>{if(document.visibilityState==='visible'&&!locked.current)refresh();},300000);
   return ()=>clearInterval(timer);
 },[autoSync,client,selected,editing,managing,visible,calendars,details]);
 async function run(fn){if(locked.current)return;locked.current=true;setBusy(true);setError('');try{await fn();}catch(e){setError(e instanceof Error&&/^(Sign-in|Calendar|CalDAV|Unsafe|Advanced|Enter|Unexpected|Invalid)/.test(e.message)?e.message:'Unable to complete the calendar request.');}finally{locked.current=false;setBusy(false);}}
 async function signIn(e){e.preventDefault();const form=e.currentTarget;const data=new FormData(form);await run(async()=>{const c=new CalDav(String(data.get('user')).trim(),String(data.get('password')));try{const cs=await c.discover(),s=cs[0]??null;const es=s?await loadVisible(cs,[s.uri],x=>c.events(x)):[];setClient(c);setCalendars(cs);setSelected(s);setVisible(s?[s.uri]:[]);if(s)acceptEvents(es);else setLastSync(null);form.reset();}catch(error){c.close();throw error;}});}
 function signOut(){client.close();setClient(null);setCalendars([]);setSelected(null);setEvents([]);setEditing(null);setDetails(null);setManaging(null);setSearch('');setError('');setAutoSync(false);setLastSync(null);setVisible([]);setColorOverrides(new Map());setSettingsOpen(false);setView("Month");setLastCalendarView("Month");}
 function refresh(){return run(async()=>{if(selected)acceptEvents(await loadVisible(calendars,visible,x=>client.events(x)));});}
 function select(uri){setSelected(calendars.find(c=>c.uri===uri));}
 function toggleCalendar(uri){return run(async()=>{const next=visible.includes(uri)?visible.filter(x=>x!==uri):[...visible,uri];setVisible(next);setEvents([]);setLastSync(null);acceptEvents(await loadVisible(calendars,next,x=>client.events(x)));});}
 const month=new Date(day.getFullYear(),day.getMonth(),1),grid=addDays(month,-month.getDay());
 const shown=viewEvents(events,view,day,search),showPicker=!search.trim()&&!['Agenda','Schedule'].includes(view);
 function refreshCalendars(){return run(async()=>{const updated=await client.discover(),found=updated.find(c=>c.uri===selected?.uri)??updated[0]??null;setCalendars(updated);setColorOverrides(old=>new Map([...old].filter(([uri])=>updated.some(c=>c.uri===uri))));setSelected(found);setEvents([]);setLastSync(null);const next=visible.filter(uri=>updated.some(c=>c.uri===uri));setVisible(next);if(found)acceptEvents(await loadVisible(updated,next,x=>client.events(x)));});}
 async function manage(name){await run(async()=>{
  const operation=managing;setManaging(null);
  try{
    const target=operation.rename?selected.uri:await client.createCalendar(name);
    if(operation.rename)await client.renameCalendar(selected,name);
    const updated=await client.discover(),found=updated.find(c=>c.uri===target&&c.name===name);
    if(!found)throw Error('Readback mismatch');
    setCalendars(updated);setColorOverrides(old=>new Map([...old].filter(([uri])=>updated.some(c=>c.uri===uri))));setSelected(found);setEvents([]);setLastSync(null);const next=[...new Set([...visible.filter(uri=>updated.some(c=>c.uri===uri)),found.uri])];setVisible(next);acceptEvents(await loadVisible(updated,next,x=>client.events(x)));
  }catch{throw Error('Calendar change was not fully confirmed. Refresh calendars before another attempt.');}
 });}
 async function importFile(input){
   const file=input.files?.[0];input.value='';const target=selected;
   if(!file||!target)return;
   await run(async()=>{
    if(file.size>maxImportBytes)throw Error('Calendar file must be at most 256 KiB.');
    const event=parseImport(new Uint8Array(await file.arrayBuffer()));
    if(!window.confirm('Import "'+event.title+'" into '+target.name+'? Existing events are not overwritten.'))return;
    await client.importSimple(target,event);
    const next=[...new Set([...visible,target.uri])];setVisible(next);try{acceptEvents(await loadVisible(calendars,next,x=>client.events(x)));}catch{throw Error("Calendar import accepted by server, but refresh failed. Refresh before retrying.");}
   });
 }
 function open(e=null){if(e){const destination=ownerOf(calendars,e);if(!destination){setError("Calendar owner could not be verified.");return;}setDetails({event:e,destination});return;}const destination=e?ownerOf(calendars,e):selected;if(!destination){setError("Calendar owner could not be verified.");return;}setEditing({event:e,destination});}
 async function save(draft){await run(async()=>{await client.save(editing.destination,draft,editing.duplicate?null:editing.event);setEditing(null);acceptEvents(await loadVisible(calendars,visible,x=>client.events(x)));});}
 async function remove(e){const owner=ownerOf(calendars,e);if(!owner){setError('Calendar owner could not be verified.');return;}if(!window.confirm('Delete this event from '+owner.name+'?'))return;await run(async()=>{await client.remove(e);setEditing(null);acceptEvents(await loadVisible(calendars,visible,x=>client.events(x)));});}
 return <main className="gc-app" data-gc-theme="auto" data-gc-accent="lagoon">
  <header><div className="brand"><span aria-hidden="true" className="mark">▦</span><strong>GoreeCloud Calendar</strong></div>{client&&<nav><button disabled={busy} onClick={()=>setDay(dayOnly(new Date()))}>Today</button><button disabled={busy} onClick={refresh}>Refresh</button><button disabled={busy} onClick={signOut}>Sign out</button></nav>}</header>
  {error&&<p role="alert" className="error">{error}</p>}
  {!client?<section className="login panel"><h1>Your time. Your cloud.</h1><p>Sign in to your existing Radicale account. Your calendar stays on your server.</p><form onSubmit={signIn}><label>Username<input name="user" autoComplete="username" required maxLength="250"/></label><label>Password<input name="password" type="password" autoComplete="current-password" required maxLength="1000"/></label><button className="primary" disabled={busy}>{busy?'Connecting…':'Sign in'}</button></form><small>Credentials are held only in memory during this session.</small></section>:
  <div className="workspace"><ForegroundReminders events={events} onEvent={open}/>{settingsOpen?<section className="panel settings-panel"><h2>Calendar settings</h2>{client.lastDiscovery&&<p role="status">Calendar discovery: {calendars.length} event calendars · {client.nonEventCalendars} other calendars · Last checked {client.lastDiscovery.toLocaleTimeString()}</p>}<div className="toolbar"><label>New event destination<select value={selected?.uri??''} disabled={busy} onChange={e=>select(e.target.value)}>{!calendars.length&&<option value="">No event calendars</option>}{calendars.map(c=><option key={c.uri} value={c.uri}>{c.name}</option>)}</select></label><label>Import ICS<input type="file" accept=".ics,text/calendar" disabled={!selected||busy} onChange={e=>importFile(e.target)}/></label><button disabled={busy} onClick={refreshCalendars}>Refresh calendars</button><button disabled={busy} onClick={()=>{setError('');setManaging({rename:false});}}>Create calendar</button>{selected&&<button disabled={busy} onClick={()=>{setError('');setManaging({rename:true});}}>Rename calendar</button>}</div><div className="toolbar"><label><input type="checkbox" checked={autoSync} disabled={busy} onChange={e=>setAutoSync(e.target.checked)}/> Auto-refresh (5 min)</label><small>{lastSync?'Last sync: '+lastSync.toLocaleString():'Not yet synchronized'}</small></div><h3>Calendar colors</h3><p>Color choices are session-only and do not change Radicale.</p><div className="calendar-colors">{calendars.map(c=><label key={c.uri} className={"calendar-filter tone-"+collectionTone(calendars,c,colorOverrides)}><span aria-hidden="true">●</span> {c.name}<select value={colorOverrides.get(c.uri)??-1} disabled={busy} onChange={e=>{const v=Number(e.target.value);setColorOverrides(old=>{const next=new Map(old);if(v<0)next.delete(c.uri);else next.set(c.uri,v);return next;});}}><option value={-1}>Automatic</option>{calendarToneNames.map((name,i)=><option key={i} value={i}>{name}</option>)}</select></label>)}</div><p>Credentials, calendar visibility and sync preferences remain in this session only.</p><button disabled={busy} onClick={signOut}>Sign out</button></section>:<><div className="toolbar"><small>New events: {selected?.name??'No calendar'}</small><label>View<select value={view} onChange={e=>{setView(e.target.value);if(!["Agenda","Schedule"].includes(e.target.value))setLastCalendarView(e.target.value);}}>{['Day','Week','Month','Year','Agenda','Schedule'].map(v=><option key={v}>{v}</option>)}</select></label><label>Search events<input type="search" value={search} onChange={e=>setSearch(e.target.value)} placeholder="Title, location, notes"/></label><button className="primary" disabled={!selected||busy} onClick={()=>open()}>＋ New event</button></div>
  <div className="calendar-filters" aria-label="Visible calendars">{calendars.map((c,i)=><button className={"calendar-filter tone-"+collectionTone(calendars,c,colorOverrides)} key={c.uri} aria-pressed={visible.includes(c.uri)} disabled={busy} onClick={()=>toggleCalendar(c.uri)}><span aria-hidden="true">●</span> {c.name}</button>)}</div>
<div aria-live="polite" className="progress">{busy?'Synchronizing…':''}</div><div className={'layout '+(!showPicker?'agenda':'')}>
  {showPicker&&view==='Month'&&<MonthBoard month={month} day={day} events={events} busy={busy} onDay={setDay} onEvent={open} tone={e=>calendarTone(calendars,e,colorOverrides)}/>}
  {showPicker&&view!=='Month'&&<section className="panel month">
    <div className="month-head"><button aria-label={'Previous '+view.toLowerCase()} onClick={()=>setDay(stepDate(day,view,-1))}>‹</button><h2>{view==='Year'?day.getFullYear():view==='Week'?fmtDate(weekStart(day))+' – '+fmtDate(addDays(weekStart(day),6)):fmtDate(day)}</h2><button aria-label={'Next '+view.toLowerCase()} onClick={()=>setDay(stepDate(day,view,1))}>›</button></div>
    {view==='Day'&&<label>Choose date<input type="date" value={dateKey(day)} onChange={e=>{if(e.target.value)setDay(new Date(e.target.value+'T00:00:00'));}}/></label>}
    {['Day','Week'].includes(view)&&<TimeGrid events={events} day={day} week={view==='Week'} busy={busy} onEvent={open} tone={e=>calendarTone(calendars,e,colorOverrides)}/>}
    {view==='Year'&&<div className="year-grid">{Array.from({length:12},(_,i)=>{const d=new Date(day.getFullYear(),i,1),stop=new Date(day.getFullYear(),i+1,1);return <button key={i} onClick={()=>{setDay(d);setView('Month');}}><strong>{d.toLocaleDateString(undefined,{month:'short'})}</strong><span>{expandRange(events,d,stop).filter(e=>overlaps(e,d,stop)).length} events</span></button>;})}</div>}
  </section>}
  <section className="panel events"><h2>{search.trim()?'Search results ('+shown.length+')':view==='Agenda'?'All events':view==='Schedule'?'Upcoming events':view==='Week'?'This week':fmtDate(day)}</h2>{view!=='Agenda'&&events.some(e=>!e.start)&&<small>Advanced date formats are listed in Agenda.</small>}{events.some(e=>e.recurring)&&<p><small>Simple daily/weekly series are read only; complex rules and timezone exceptions are not expanded. Schedule expands supported series 90 days ahead.</small></p>}{!shown.length&&<p>No events to display.</p>}{shown.map(e=><button className="event" key={e.uri+":"+(e.start?.toISOString()??"")} disabled={busy} onClick={()=>open(e)}><strong>{e.title}</strong><span>{e.start?(e.start.toLocaleDateString()+' · '+(e.allDay?'All day':fmtTime(e.start))):(e.rawStart??'Unknown date')}{!e.editable?' · Read only':''} · {ownerOf(calendars,e)?.name??'Unknown calendar'}</span>{e.location&&<small>{e.location}</small>}</button>)}</section></div></>}<nav className="bottom-nav" aria-label="Calendar sections">{["Calendar","Agenda","Upcoming","Settings"].map(x=><button key={x} aria-current={destination===x?"page":undefined} onClick={()=>navigate(x)}>{x}</button>)}</nav></div>}
  {managing&&<CalendarNameDialog rename={managing.rename} initial={managing.rename?selected.name:''} busy={busy} error={error} close={()=>setManaging(null)} save={manage}/>}
  {details&&<EventDetails event={details.event} calendarName={details.destination.name} close={()=>setDetails(null)} edit={()=>{setEditing(details);setDetails(null);}} duplicate={()=>{setEditing({...details,duplicate:true});setDetails(null);}} remove={()=>{const e=details.event;setDetails(null);remove(e);}}/>}
  {editing&&<Editor key={editing.event?.uri??'new'} event={editing.event} duplicate={editing.duplicate} calendarName={editing.destination.name} day={day} busy={busy} requestError={error} close={()=>setEditing(null)} save={save} remove={remove}/>}
 </main>;
}
function CalendarNameDialog({rename,initial,busy,error,close,save}){
 const dialog=useRef(null);const [name,setName]=useState(initial);
 React.useEffect(()=>{dialog.current.showModal();},[]);
 return <dialog ref={dialog} onCancel={e=>{e.preventDefault();if(!busy)close();}}><h2>{rename?'Rename calendar':'Create calendar'}</h2><form onSubmit={e=>{e.preventDefault();if(name.trim())save(name.trim());}}><label>Calendar name<input autoFocus required maxLength={120} value={name} onChange={e=>setName(e.target.value)}/></label>{error&&<p role="alert">{error}</p>}<div className="actions"><button type="button" disabled={busy} onClick={close}>Cancel</button><button className="primary" disabled={busy||!name.trim()}>{rename?'Rename':'Create'}</button></div></form></dialog>;
}
function EventDetails({event,calendarName,close,edit,remove,duplicate}){
 const ref=useRef(null),[error,setError]=useState('');
 React.useEffect(()=>{ref.current.showModal();},[]);
 const end=event.allDay&&event.end?addDays(event.end,-1):event.end;
 const date=(d,raw)=>d?fmtDate(d)+(event.allDay?'':' · '+fmtTime(d)):raw??'Unknown date';
 function exportEvent(){if(!window.confirm('Export the original resource, including private notes and recurring-series data?'))return;try{downloadResource(event);}catch{setError('Calendar export failed.');}}
 return <dialog ref={ref} onCancel={e=>{e.preventDefault();close();}}><h2>{event.title}</h2><dl className="event-details"><dt>Calendar</dt><dd>{calendarName}</dd><dt>Starts</dt><dd>{date(event.start,event.rawStart)}</dd><dt>{event.allDay?'Last day (inclusive)':'Ends'}</dt><dd>{date(end)}</dd>{event.location&&<><dt>Location</dt><dd>{event.location}</dd></>}{event.description&&<><dt>Notes</dt><dd>{event.description}</dd></>}</dl>{!event.editable&&<p>Read only · Advanced or unversioned resource. Original data is preserved.</p>}{error&&<p role="alert">{error}</p>}<div className="actions"><button onClick={close}>Close</button><button onClick={exportEvent}>Export ICS</button>{event.editable&&<><button onClick={remove}>Delete</button><button onClick={duplicate}>Duplicate</button><button className="primary" onClick={edit}>Edit</button></>}</div></dialog>;
}
function Editor({event,duplicate=false,calendarName,day,busy,requestError,close,save,remove}){
 const [allDay,setAllDay]=useState(event?.allDay??false);
 const base=event?.start??new Date(day.getFullYear(),day.getMonth(),day.getDate(),9);
 const stop=event?.end??new Date(+base+3600000);
 const [start,setStart]=useState(allDay?dateKey(base):dateInput(base)),[end,setEnd]=useState(allDay?dateKey(stop):dateInput(stop));
 const [validation,setValidation]=useState('');
 const asDate=s=>allDay?new Date(s+'T00:00:00'):new Date(s);
 function toggle(v){setAllDay(v);if(v){setStart(start.slice(0,10));setEnd(dateKey(addDays(new Date(start.slice(0,10)+'T00:00:00'),1)));}else{setStart(start.slice(0,10)+'T09:00');setEnd(start.slice(0,10)+'T10:00');}}
 function submit(e){e.preventDefault();const d=new FormData(e.currentTarget),s=asDate(start),t=asDate(end);if(!d.get('title')?.trim()||!(t>s)){setValidation('Enter a title and an end after the start.');return;}save({title:String(d.get('title')),description:String(d.get('description')),location:String(d.get('location')),start:s,end:t,allDay});}
 function exportEvent(){if(!event||!window.confirm('Export the original resource, including private notes, attendees and any recurring-series data?'))return;try{downloadResource(event);}catch{setValidation('Calendar export failed.');}}
 const dialog=useRef(null);React.useEffect(()=>{dialog.current.showModal();},[]);
 return <dialog ref={dialog} onCancel={e=>{e.preventDefault();if(!busy)close();}}><h2>{duplicate?'Duplicate event':event?(event.editable?'Edit event':event.title):'New event'}</h2><p className="muted">{calendarName}</p>{duplicate&&<p>A new event will be created in this calendar. The original will remain unchanged.</p>}{event&&!event.editable?<><p>Advanced event · Read only</p><p>{event.start?.toLocaleString()??event.rawStart}</p><p>{event.location}</p><p>{event.description}</p><button onClick={exportEvent}>Export ICS</button><button onClick={close}>Close</button>{validation&&<p role="alert">{validation}</p>}</>:<form onSubmit={submit}><label>Title<input name="title" required defaultValue={event?.title??''}/></label><label className="check"><input type="checkbox" checked={allDay} onChange={e=>toggle(e.target.checked)}/> All day</label><label>Start<input required type={allDay?'date':'datetime-local'} value={start} onChange={e=>setStart(e.target.value)}/></label><label>{allDay?'End (exclusive date)':'End'}<input required type={allDay?'date':'datetime-local'} value={end} onChange={e=>setEnd(e.target.value)}/></label><label>Location<input name="location" defaultValue={event?.location??''}/></label><label>Notes<textarea name="description" defaultValue={event?.description??''}/></label>{(validation||requestError)&&<p role="alert">{validation||requestError}</p>}<div className="actions">{event&&!duplicate&&<button type="button" disabled={busy} onClick={exportEvent}>Export ICS</button>}{event&&!duplicate&&<button type="button" disabled={busy} onClick={()=>remove(event)}>Delete</button>}<button type="button" disabled={busy} onClick={close}>Cancel</button><button className="primary" disabled={busy}>Save</button></div></form>}</dialog>;
}
createRoot(document.getElementById('root')).render(<App/>);
