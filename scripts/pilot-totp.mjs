// Local fictional pilot only. RFC 6238 SHA-1 / 30-second / six-digit TOTP.
import {createHmac} from "node:crypto";
export function pilotTotp(secret){
 const alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
 let bits=0,value=0;const bytes=[];
 for(const c of secret.toUpperCase().replace(/=+$/,"")){const n=alphabet.indexOf(c);if(n<0)throw Error("Invalid fictional TOTP key");value=(value<<5)|n;bits+=5;if(bits>=8){bits-=8;bytes.push((value>>bits)&255);}}
 const counter=Buffer.alloc(8);counter.writeBigUInt64BE(BigInt(Math.floor(Date.now()/30000)));
 const digest=createHmac("sha1",Buffer.from(bytes)).update(counter).digest();const offset=digest[19]&15;
 return String((digest.readUInt32BE(offset)&0x7fffffff)%1000000).padStart(6,"0");
}
