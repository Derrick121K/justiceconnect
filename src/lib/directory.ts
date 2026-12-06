export type DirectoryProfile = {
  id: string;
  public_name: string;
  practitioner_type: string;
  biography: string | null;
  years_experience: number | null;
  accepts_remote_matters: boolean;
  practice_names: string[];
  location_names: string[];
};
