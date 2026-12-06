export const specialistModules = {
  "litigation": {
    "label": "Litigation",
    "records": {
      "court_case": [
        "Court proceedings",
        "Case number",
        "Court / forum"
      ],
      "pleading": [
        "Pleading or filing",
        "Filing reference",
        "Responsible party"
      ],
      "evidence": [
        "Evidence register",
        "Exhibit reference",
        "Source / custodian"
      ],
      "court_order": [
        "Court order record",
        "Order reference",
        "Court / issuing authority"
      ]
    }
  },
  "collections": {
    "label": "Debt collection",
    "records": {
      "debtor": [
        "Debtor account",
        "Account reference",
        "Debtor"
      ],
      "demand": [
        "Demand correspondence",
        "Letter reference",
        "Recipient"
      ],
      "repayment": [
        "Repayment proposal",
        "Proposal reference",
        "Debtor / creditor"
      ],
      "collection": [
        "Collection follow-up",
        "Follow-up reference",
        "Contact"
      ]
    }
  },
  "conveyancing": {
    "label": "Conveyancing",
    "records": {
      "transfer": [
        "Property transfer",
        "Property / title reference",
        "Buyer and seller"
      ],
      "clearance": [
        "Clearance requirement",
        "Clearance reference",
        "Issuing authority"
      ],
      "lodgement": [
        "Lodgement record",
        "Lodgement reference",
        "Deeds office / agent"
      ],
      "registration": [
        "Registration milestone",
        "Registration reference",
        "Responsible party"
      ]
    }
  },
  "estates": {
    "label": "Estates and wills",
    "records": {
      "estate_asset": [
        "Estate asset",
        "Asset reference",
        "Owner / custodian"
      ],
      "estate_liability": [
        "Estate liability",
        "Liability reference",
        "Creditor"
      ],
      "beneficiary": [
        "Beneficiary record",
        "Beneficiary reference",
        "Beneficiary"
      ],
      "distribution": [
        "Proposed distribution",
        "Distribution reference",
        "Beneficiary"
      ],
      "will_review": [
        "Will review record",
        "Version reference",
        "Testator / reviewer"
      ]
    }
  },
  "property": {
    "label": "Property and rentals",
    "records": {
      "rental_property": [
        "Property register",
        "Property reference",
        "Owner"
      ],
      "lease": [
        "Lease register",
        "Lease reference",
        "Tenant"
      ],
      "inspection": [
        "Inspection record",
        "Inspection reference",
        "Inspector / tenant"
      ],
      "maintenance": [
        "Maintenance request",
        "Job reference",
        "Contractor"
      ],
      "rental_charge": [
        "Rental charge record",
        "Charge reference",
        "Tenant"
      ]
    }
  },
  "schemes": {
    "label": "Sectional title",
    "records": {
      "scheme_unit": [
        "Scheme unit",
        "Unit reference",
        "Owner"
      ],
      "levy": [
        "Levy assessment record",
        "Levy reference",
        "Owner / unit"
      ],
      "scheme_resolution": [
        "Resolution register",
        "Resolution reference",
        "Trustees / body corporate"
      ],
      "scheme_notice": [
        "Notice register",
        "Notice reference",
        "Recipient"
      ]
    }
  },
  "other": {
    "label": "Other legal work",
    "records": {
      "contract": [
        "Contract register",
        "Agreement reference",
        "Parties"
      ],
      "employment": [
        "Employment matter",
        "Case reference",
        "Employer / employee"
      ],
      "family": [
        "Family matter",
        "Case reference",
        "Relevant party"
      ],
      "criminal": [
        "Criminal proceedings",
        "Case reference",
        "Court / party"
      ],
      "immigration": [
        "Immigration application",
        "Application reference",
        "Applicant"
      ],
      "conflict": [
        "Conflict review record",
        "Review reference",
        "Party screened"
      ]
    }
  }
} as const;
export const specialistKinds = Object.values(specialistModules).flatMap(module=>Object.entries(module.records).map(([id,labels])=>({id,labels,module:module.label})));
export function getSpecialistKind(id:string){return specialistKinds.find(item=>item.id===id);}
export const recordStatuses=["open","in_progress","awaiting_review","completed","cancelled"] as const;
