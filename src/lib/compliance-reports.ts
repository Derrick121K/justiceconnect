export const reportCategories={
 service_complaint:"Service complaint",professional_conduct:"Professional conduct",privacy:"Privacy concern",security_incident:"Security incident",other:"Other concern"
} as const;
export const reportUrgencies=["normal","high","critical"] as const;
export const reportStatuses=["submitted","investigating","resolved","closed"] as const;
export function isReportCategory(value:string):value is keyof typeof reportCategories{return Object.prototype.hasOwnProperty.call(reportCategories,value);}
export function allowedReportTransitions(status:string):readonly string[]{
 switch(status){case "submitted":return ["investigating"];case "investigating":return ["resolved"];case "resolved":return ["investigating","closed"];default:return [];}
}
export function reportCategoryLabel(category:string){return isReportCategory(category)?reportCategories[category]:category;}
