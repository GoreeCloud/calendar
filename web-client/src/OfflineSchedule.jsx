import React,{useRef,useState,useEffect} from 'react';
import {encryptSnapshot,decryptSnapshot} from './encrypted-snapshot.js';
import {decodeOffline,maxOfflineFileBytes} from './offline-schedule.js';
import {parseDate} from './dav.js';
export default function OfflineSchedule({data,close}){
 const [busy,setBusy]=useState(false),[message,setMessage]=useState(''),[schedule,setSchedule]=useState(null);
 const dialog=useRef(null),retry=useRef(0),locked=useRef(false);
 useEffect(()=>{dialog.current.showModal();return()=>data?.fill(0);},[]);
 async function submit(e){
  e.preventDefault();if(locked.current)return;
  if(Date.now()<retry.current){setMessage('Wait a few seconds before retrying.');return;}
  const form=e.currentTarget,fields=new FormData(form),pass=String(fields.get('pass')??''),file=fields.get('file');
  if(data&&pass!==fields.get('confirm')){setMessage('Passphrases do not match.');return;}
  if(!data&&(!file?.size||file.size>maxOfflineFileBytes)){setMessage('Choose a bounded encrypted schedule file.');return;}
  locked.current=true;setBusy(true);setMessage('');form.reset();let clear;
  try{
   if(data){
    const envelope=await encryptSnapshot(data,pass),url=URL.createObjectURL(new Blob([envelope],{type:'application/octet-stream'}));
    const link=document.createElement('a');link.href=url;link.download='calendar-schedule.gcalsnap';link.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
    setMessage('Encrypted download requested. Verify the saved file.');
   }else{
    clear=await decryptSnapshot(new Uint8Array(await file.arrayBuffer()),pass);setSchedule(decodeOffline(clear));
   }
  }catch(err){retry.current=Date.now()+3000;setMessage(err instanceof Error?err.message:'Unable to process encrypted schedule.');}
  finally{clear?.fill(0);locked.current=false;setBusy(false);}
 }
 const fmt=(raw,allDay)=>parseDate(raw).toLocaleString(undefined,allDay?{dateStyle:'medium'}:{dateStyle:'medium',timeStyle:'short'});
 return <dialog className="event-fullscreen" ref={dialog} onCancel={e=>{e.preventDefault();if(!busy)close();}}><h2>{data?'Encrypted schedule export':'Offline schedule'}</h2>
 {schedule?<><p>Read-only snapshot · Captured {new Date(schedule.captured).toLocaleString()}</p><p>Not live data. No calendar network requests or server changes.</p>{schedule.entries.map((e,i)=><p key={i}><strong>{e.title}</strong><br/>{e.calendar} · {fmt(e.start,e.allDay)} – {fmt(e.end,e.allDay)}{e.allDay?' (exclusive end)':''}</p>)}<button onClick={()=>setSchedule(null)}>Lock</button></>:<form onSubmit={submit}><p>{data?'Includes visible event titles, calendar names and supported dates only. Recurring series are not expanded. No credentials, notes, attendees, locations or resource URLs.':'Unlock a previously exported encrypted schedule without signing in. The web application must already be loaded.'}</p><p>Use a separate long passphrase, not your Radicale password. No recovery is available.</p>{!data&&<label>Encrypted file<input type="file" name="file" accept=".gcalsnap" required disabled={busy}/></label>}<label>Snapshot passphrase<input name="pass" type="password" autoComplete="off" required disabled={busy}/></label>{data&&<label>Confirm passphrase<input name="confirm" type="password" autoComplete="off" required disabled={busy}/></label>}<button className="primary" disabled={busy}>{busy?'Working…':data?'Encrypt and download':'Unlock schedule'}</button>{message&&<p role="status">{message}</p>}</form>}<button disabled={busy} onClick={close}>Close</button></dialog>;
}
