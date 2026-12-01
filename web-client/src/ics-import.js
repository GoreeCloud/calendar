import {parseEvent,parseDate} from './dav.js';
export const maxImportBytes=256*1024;
export function parseImport(bytes){
 if(!bytes.length||bytes.length>maxImportBytes)throw Error('Calendar file must be at most 256 KiB.');
 let raw;try{raw=new TextDecoder('utf-8',{fatal:true}).decode(bytes);}catch{throw Error('Invalid UTF-8 calendar file.');}
 if(raw.replace(/\r\n/g,'\n').includes('\r')||raw.includes('\0'))throw Error('Invalid calendar file.');
 const e=parseEvent('https://fixture.invalid/import.ics','"import"',raw),lines=raw.replace(/\r?\n[ \t]/g,'').split(/\r?\n/).filter(Boolean);
 const i=lines.indexOf('BEGIN:VEVENT'),j=lines.indexOf('END:VEVENT'),body=lines.slice(i+1,j),stamp=body.find(x=>x.startsWith('DTSTAMP:'))?.slice(8),sequence=body.find(x=>x.startsWith('SEQUENCE:'))?.slice(9);
 const validEnvelope=i>0&&j>i&&j===lines.length-2&&lines.slice(1,i).every(l=>l==='VERSION:2.0'||l.startsWith('PRODID:')||l==='CALSCALE:GREGORIAN')&&lines.filter(l=>l.startsWith('PRODID:')).length===1&&lines.filter(l=>l==='CALSCALE:GREGORIAN').length<=1;
 if(!validEnvelope||!stamp?.endsWith('Z')||!parseDate(stamp)||(sequence!==undefined&&(!/^\d{1,10}$/.test(sequence)||Number(sequence)>2147483647))||lines[0]!=='BEGIN:VCALENDAR'||lines.at(-1)!=='END:VCALENDAR'||lines.filter(l=>l==='BEGIN:VCALENDAR').length!==1||lines.filter(l=>l==='END:VCALENDAR').length!==1||lines.filter(l=>l==='END:VEVENT').length!==1||lines.filter(l=>l==='VERSION:2.0').length!==1||!e.editable||!e.uid||e.uid.length>255||/[\x00-\x1f\x7f]/.test(e.uid)||!e.title.trim())throw Error('Calendar import supports one simple, valid iCalendar 2.0 event.');
 return e;
}
