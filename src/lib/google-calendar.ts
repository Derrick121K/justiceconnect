// Hand off only availability. The user edits and saves the event in their own calendar.
export function googleCalendarUrl(start: string, end: string) {
  const stamp = (value: string) => new Date(value).toISOString().replace(/[-:]/g,"").replace(/\.\d{3}/,"");
  const query = new URLSearchParams({action:"TEMPLATE",text:"Private appointment",
    dates:stamp(start)+"/"+stamp(end),ctz:"Africa/Johannesburg"});
  return "https://calendar.google.com/calendar/render?" + query;
}
