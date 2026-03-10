import { Injectable } from "@angular/core";
import { HttpClient } from "@angular/common/http";
import { Observable } from "rxjs";

export interface UploadResult {
  uploaded: { name: string; url: string }[];
}

@Injectable({ providedIn: "root" })
export class UploadService {
  constructor(private http: HttpClient) {}

  upload(files: File[]): Observable<UploadResult> {
    const formData = new FormData();
    for (const file of files) {
      formData.append("files", file, file.name);
    }
    return this.http.post<UploadResult>("/api/upload", formData);
  }
}
