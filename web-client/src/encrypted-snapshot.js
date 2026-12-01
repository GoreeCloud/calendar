// Versioned encrypted snapshot codec. No persistence, network or credential storage.
export const maxSnapshotBytes=4*1024*1024;
const prefix=Uint8Array.from([71,67,65,76,83,78,65,80,1]),headerLength=37,tagLength=16;
function passwordBytes(passphrase){
 if(typeof passphrase!=='string')throw Error('Invalid snapshot passphrase.');
 const bytes=new TextEncoder().encode(passphrase);
 if([...passphrase].length<12||bytes.length>1024)throw Error('Use a separate passphrase of at least 12 characters and at most 1024 UTF-8 bytes.');
 return bytes;
}
function cryptoApi(){if(!globalThis.crypto?.subtle)throw Error('Encrypted snapshots require a secure browser context.');return globalThis.crypto;}
async function derive(api,password,salt){
 try{
  const input=await api.subtle.importKey('raw',password,'PBKDF2',false,['deriveKey']);
  return await api.subtle.deriveKey({name:'PBKDF2',hash:'SHA-256',iterations:600000,salt},input,{name:'AES-GCM',length:256},false,['encrypt','decrypt']);
 }finally{password.fill(0);}
}
export async function encryptSnapshot(plaintext,passphrase){
 if(!(plaintext instanceof Uint8Array)||!plaintext.length||plaintext.length>maxSnapshotBytes)throw Error('Snapshot size is outside the allowed range.');
 const api=cryptoApi(),password=passwordBytes(passphrase),data=new Uint8Array(plaintext);
 try{
  const salt=api.getRandomValues(new Uint8Array(16)),nonce=api.getRandomValues(new Uint8Array(12));
  const header=new Uint8Array(headerLength);header.set(prefix);header.set(salt,9);header.set(nonce,25);
  const key=await derive(api,password,salt);
  const encrypted=new Uint8Array(await api.subtle.encrypt({name:'AES-GCM',iv:nonce,additionalData:header,tagLength:128},key,data));
  const result=new Uint8Array(headerLength+encrypted.length);result.set(header);result.set(encrypted,headerLength);return result;
 }finally{data.fill(0);password.fill(0);}
}
export async function decryptSnapshot(envelope,passphrase){
 if(!(envelope instanceof Uint8Array)||envelope.length<=headerLength+tagLength||envelope.length>headerLength+maxSnapshotBytes+tagLength||!prefix.every((v,i)=>envelope[i]===v))throw Error('Unsupported or invalid encrypted snapshot.');
 const api=cryptoApi(),password=passwordBytes(passphrase),data=new Uint8Array(envelope);
 try{
  const header=data.slice(0,headerLength),salt=header.slice(9,25),nonce=header.slice(25);
  const key=await derive(api,password,salt);
  try{return new Uint8Array(await api.subtle.decrypt({name:'AES-GCM',iv:nonce,additionalData:header,tagLength:128},key,data.slice(headerLength)));}
  catch{throw Error('Snapshot passphrase is incorrect or data is damaged.');}
 }finally{password.fill(0);}
}
