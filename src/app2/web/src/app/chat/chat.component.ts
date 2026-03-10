import { Component, ViewChild, ElementRef, AfterViewChecked } from "@angular/core";
import { CommonModule } from "@angular/common";
import { FormsModule } from "@angular/forms";
import { ChatService, ChatResponse } from "./chat.service";

interface Message {
  role: "user" | "assistant";
  content: string;
}

@Component({
  selector: "app-chat",
  standalone: true,
  imports: [CommonModule, FormsModule],
  templateUrl: "./chat.component.html",
  styleUrl: "./chat.component.css",
})
export class ChatComponent implements AfterViewChecked {
  messages: Message[] = [];
  input = "";
  loading = false;
  error: string | null = null;

  @ViewChild("scrollTarget") private scrollTarget!: ElementRef;

  constructor(private chatService: ChatService) {}

  ngAfterViewChecked(): void {
    this.scrollToBottom();
  }

  send(): void {
    const text = this.input.trim();
    if (!text || this.loading) return;

    this.messages.push({ role: "user", content: text });
    this.input = "";
    this.loading = true;
    this.error = null;

    this.chatService.send(text).subscribe({
      next: (res: ChatResponse) => {
        this.messages.push({ role: "assistant", content: res.reply });
        this.loading = false;
      },
      error: (err: { error?: { error?: string } }) => {
        this.error = err.error?.error || "Failed to get response";
        this.loading = false;
      },
    });
  }

  onKeydown(event: KeyboardEvent): void {
    if (event.key === "Enter" && !event.shiftKey) {
      event.preventDefault();
      this.send();
    }
  }

  private scrollToBottom(): void {
    try {
      this.scrollTarget?.nativeElement?.scrollIntoView({ behavior: "smooth" });
    } catch { /* noop */ }
  }
}
