export const documentTemplates = {
 engagement:{title:"Legal services engagement",sections:["Parties and authority","Scope and exclusions","Fees and disbursements","Communication and client responsibilities","Confidentiality and conflicts","Termination and review","Execution instructions"]},
 agreement:{title:"Commercial agreement",sections:["Parties","Definitions","Scope and obligations","Consideration","Duration and termination","Dispute resolution","Execution instructions"]},
 demand:{title:"Letter of demand",sections:["Addressee and reference","Background and supporting facts","Amount or remedy requested","Reviewed response deadline","Proposed next steps","Authorised contact"]},
 will:{title:"Last will and testament",sections:["Testator and instructions","Executor nomination","Beneficiaries","Specific bequests","Residue and contingencies","Professional review and lawful execution instructions"]},
 estate:{title:"Estate administration report",sections:["Estate details and authority","Assets and liabilities","Beneficiaries","Outstanding evidence","Administration milestones","Reviewer decision"]},
 employment:{title:"Employment agreement",sections:["Employer and employee","Position and duties","Hours and workplace","Remuneration and benefits","Leave and policies","Termination and review","Execution instructions"]},
 conveyancing:{title:"Property transfer report",sections:["Property reference","Parties and instructions","Agreement and financing","Clearances and evidence","Lodgement and registration","Outstanding actions"]},
 affidavit:{title:"Affidavit working draft",sections:["Deponent details","Capacity and personal knowledge","Facts in chronological order","Supporting exhibits","Commissioner and execution requirements"]},
 client_update:{title:"Client matter update",sections:["Matter reference","Work completed","Current status","Outstanding instructions","Next steps and review"]},
 receipt:{title:"Receipt preparation worksheet",sections:["Payer and reference","Payment evidence","Amount and date","Allocation review","Authorised reviewer"]},
} as const;
export type TemplateKey=keyof typeof documentTemplates;
export function isDocumentTemplate(key:string):key is TemplateKey{return Object.prototype.hasOwnProperty.call(documentTemplates,key)}
