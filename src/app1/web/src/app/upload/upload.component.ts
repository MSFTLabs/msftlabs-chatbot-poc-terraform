import { Component } from "@angular/core";
import { CommonModule } from "@angular/common";
import { UploadService, UploadResult } from "./upload.service";

@Component({
  selector: "app-upload",
  standalone: true,
  imports: [CommonModule],
  templateUrl: "./upload.component.html",
  styleUrl: "./upload.component.css",
})
export class UploadComponent {
  selectedFiles: File[] = [];
  uploading = false;
  results: UploadResult | null = null;
  error: string | null = null;

  private readonly allowedExtensions = new Set([
    ".pdf", ".doc", ".docx", ".txt", ".csv", ".json",
  ]);

  constructor(private uploadService: UploadService) {}

  onFilesSelected(event: Event): void {
    const input = event.target as HTMLInputElement;
    if (input.files) {
      this.addFiles(Array.from(input.files));
    }
  }

  onDragOver(event: DragEvent): void {
    event.preventDefault();
    event.stopPropagation();
  }

  onDrop(event: DragEvent): void {
    event.preventDefault();
    event.stopPropagation();
    if (event.dataTransfer?.files) {
      this.addFiles(Array.from(event.dataTransfer.files));
    }
  }

  removeFile(index: number): void {
    this.selectedFiles.splice(index, 1);
  }

  upload(): void {
    if (this.selectedFiles.length === 0) return;
    this.uploading = true;
    this.error = null;
    this.results = null;

    this.uploadService.upload(this.selectedFiles).subscribe({
      next: (res: UploadResult) => {
        this.results = res;
        this.selectedFiles = [];
        this.uploading = false;
      },
      error: (err: { error?: { error?: string } }) => {
        this.error = err.error?.error || "Upload failed";
        this.uploading = false;
      },
    });
  }

  private addFiles(files: File[]): void {
    for (const file of files) {
      const ext = file.name.substring(file.name.lastIndexOf(".")).toLowerCase();
      if (!this.allowedExtensions.has(ext)) {
        this.error = `File type ${ext} is not allowed. Allowed: PDF, DOC, DOCX, TXT, CSV, JSON`;
        continue;
      }
      if (file.size > 50 * 1024 * 1024) {
        this.error = `${file.name} exceeds the 50 MB limit`;
        continue;
      }
      this.selectedFiles.push(file);
    }
  }
}
