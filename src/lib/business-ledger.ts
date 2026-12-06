export const businessAccounts = ["business_bank","accounts_receivable","equipment","accounts_payable","capital","fee_income","other_income","operating_expense","payroll_expense"] as const;
export const accountLabel=(code:string)=>code.replaceAll("_"," ");
export function businessMinor(value:string):number|null {
 if(!/^\d{1,10}(\.\d{1,2})?$/.test(value))return null;
 const [whole,fraction=""]=value.split(".");
 const cents=Number(whole)*100+Number(fraction.padEnd(2,"0"));
 return Number.isSafeInteger(cents)&&cents>0&&cents<=999999999999?cents:null;
}
