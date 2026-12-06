import {chromium} from "@playwright/test";
import {pilotTotp} from "./pilot-totp.mjs";
import {readFileSync,writeFileSync} from "node:fs";
const base="http://127.0.0.1:57430";
if(process.env.NEXT_PUBLIC_JC_BOARD_PILOT!=="true"||process.env.NEXT_PUBLIC_SUPABASE_URL!=="http://127.0.0.1:57421")throw Error("Only isolated board pilot may be tested.");
const credentials=readFileSync("Fictional-board-accounts.txt","utf8").split(/\r?\n/);
const api=JSON.parse(readFileSync("board-pilot-acceptance.json","utf8"));
if(api.sourceCommit!==process.env.JC_BOARD_SOURCE_COMMIT)throw Error("Source mismatch.");
const MA="b0000000-0000-4000-8000-000000000021",A="b0000000-0000-4000-8000-000000000001";
const checks=[];
async function ready(){for(let i=0;i<90;i++){try{const r=await fetch(base+"/board-demo");if(r.ok)return;}catch{}await new Promise(resolve=>setTimeout(resolve,1000));}throw Error("Local board server did not become ready.");}
await ready();
const browser=await chromium.launch({headless:true});
async function check(page,route,expected,label){
 await page.goto(base+route,{waitUntil:"domcontentloaded"});
 await page.getByText(expected,{exact:false}).filter({visible:true}).first().waitFor({state:"visible",timeout:15000});
 if(new URL(page.url()).pathname==="/login"&&route!=="/login")throw Error("Unexpected login redirect: "+label);
 checks.push(label);console.log("PASS "+label);
}
async function account(alias,run){
 const email="jc-board-"+alias+"@example.com",index=credentials.indexOf(email);
 if(index<0||!credentials[index+1])throw Error("Missing local fixture credentials: "+alias);
 const context=await browser.newContext();
 try{
  const page=await context.newPage();await page.goto(base+"/login",{waitUntil:"domcontentloaded"});
  await page.getByLabel("Email address").fill(email);await page.getByLabel("Password",{exact:true}).fill(credentials[index+1]);
  await page.getByRole("button",{name:"Sign in securely"}).click();
  await page.waitForURL(url=>url.pathname==="/dashboard",{timeout:20000});
  checks.push(alias+" browser sign-in");
  if(["compliance","platform"].includes(alias)){
   const destination=alias==="platform"?"/platform-admin":"/admin";
   await page.getByRole("link",{name:"Open administration workspace",exact:true}).click();
   await page.waitForURL(url=>url.pathname==="/security/mfa",{timeout:15000});
   checks.push(alias+" AAL1 blocked from privileged workspace");
   const key=credentials[index+2]?.replace("Fictional TOTP setup key: ","");if(!key)throw Error("Missing fictional MFA setup key");
   await page.getByLabel("Authenticator code").fill(pilotTotp(key));
   await page.getByRole("button",{name:"Verify authenticator"}).click();
   await page.waitForURL(url=>url.pathname===destination,{timeout:20000});
   checks.push(alias+" actual TOTP verification");
  }
  if(alias==="client-a" && await page.getByRole("link",{name:"Open administration workspace",exact:true}).count())throw Error("Privileged workspace link exposed to client");
  await run(page);
 }finally{await context.close();}
}
try{
 const guest=await browser.newPage();await check(guest,"/board-demo","FICTIONAL BOARD PILOT","Pilot banner and presentation index");
 await check(guest,"/lawyers","Fictional Practitioner A","Public directory renders fixture");await guest.close();
 await account("client-a",async page=>{
  await check(page,"/dashboard","Fictional contract enquiry","Client sees own enquiry");
  await check(page,"/dashboard/reports","Fictional service feedback","Client report visible");
 });
 await account("owner-a",async page=>{
  await check(page,"/jcstudio","Fictional contract administration","JCStudio dashboard loads real matter");
  await check(page,"/jcstudio/matters/"+MA,"Fictional contract administration","Matter detail opens");
  await check(page,"/jcstudio/matters/"+MA+"/registers","Fictional agreement register","Specialist record visible");
  await check(page,"/jcstudio/billing","Fictional Client A","Billing record visible");
  await check(page,"/jcstudio/people/"+A,"Fictional Employee A","Firm employee register visible");
  await check(page,"/jcstudio/documents/studio","Document Studio","Document editor opens");
  await check(page,"/jcstudio/accounting/"+A+"/reconciliation","BOARD-LINE","Bank reconciliation renders posted statement");
  await check(page,"/jcstudio/accounting/"+A+"/reconciliation","Independent cumulative bank period closure","Period closure panel renders");
  await check(page,"/jcstudio/accounting/"+A+"/trust","BOARD-TRUST","Trust register renders fictional posted receipt");
  await check(page,"/jcstudio/accounting/"+A+"/trust","Section 86 interest evidence","Interest evidence panel renders");
  await check(page,"/jcstudio/matters/"+MA+"/workflows","Staged matter workflows","Specialist stages render");
  await page.goto(base+"/jcstudio/matters/"+MA+"/document-versions",{waitUntil:"domcontentloaded"});
  await page.getByRole("heading",{name:"Fictional board memo",exact:true}).waitFor({state:"visible",timeout:15000});
  await page.getByText("Review of Fictional contract administration for Fictional Client A.",{exact:false}).filter({visible:true}).first().waitFor({state:"visible",timeout:15000});
  checks.push("Generated document heading and merged body render");console.log("PASS Generated document heading and merged body render");
  await page.getByRole("link",{name:"Print / save PDF",exact:true}).first().click();
  await page.getByRole("heading",{name:"Fictional board memo",exact:true}).waitFor({state:"visible",timeout:15000});
  await page.getByText("INTERNAL DRAFT · NOT EXECUTED",{exact:true}).waitFor({state:"visible",timeout:15000});
  checks.push("Printable draft opens with non-execution notice");console.log("PASS Printable draft opens with non-execution notice");
  await check(page,"/jcstudio/matters/"+MA+"/document-versions","Authenticated internal electronic signatures","Signature panel renders");
  await check(page,"/jcstudio/people/"+A,"Issued payslip records","Issued payroll panel renders");
 });
 await account("employee-a",async page=>{await check(page,"/jcstudio/people/"+A,"Fictional Employee A","Employee self-service opens");await page.locator('a[href*="/issued/"]').first().click();await page.getByText("Reviewed fixed-salary payslip",{exact:false}).first().waitFor({state:"visible",timeout:15000});checks.push("Employee opens issued payslip");});
 await account("compliance",async page=>{await check(page,"/admin","Verification operations","Compliance Centre loads");await check(page,"/admin/reports","Fictional service feedback","Compliance report queue renders");});
 await account("platform",async page=>{await check(page,"/platform-admin","Platform Administration","Platform Administration opens");await check(page,"/platform-admin","Recent system audit events","Audit activity visible");await check(page,"/platform-admin","Vault security monitoring","Scanner health panel renders");});
 await account("owner-b",async page=>{
  await check(page,"/jcstudio/matters","Fictional estate administration","Firm B sees its own case");
  await page.goto(base+"/jcstudio/matters/"+MA,{waitUntil:"domcontentloaded"});
  if(await page.getByText("Fictional contract administration",{exact:true}).count())throw Error("Cross-tenant matter disclosure");
  checks.push("Firm B cannot render Firm A confidential case");
 });
 writeFileSync("board-browser-acceptance.json",JSON.stringify({sourceCommit:api.sourceCommit,checkedAt:new Date().toISOString(),passed:checks},null,2),{flag:"wx",mode:0o600});
}finally{await browser.close();}
