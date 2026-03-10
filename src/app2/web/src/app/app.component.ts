import { Component } from "@angular/core";
import { RouterOutlet } from "@angular/router";

@Component({
  selector: "app-root",
  standalone: true,
  imports: [RouterOutlet],
  template: `
    <div class="app-shell">
      <header class="app-header">
        <h1>RAG Chat</h1>
      </header>
      <router-outlet />
    </div>
  `,
  styles: [`
    .app-shell {
      display: flex;
      flex-direction: column;
      height: 100vh;
    }
    .app-header {
      background: #0078d4;
      color: #fff;
      padding: 12px 24px;
      flex-shrink: 0;
    }
    .app-header h1 {
      margin: 0;
      font-size: 1.25rem;
      font-weight: 600;
    }
  `],
})
export class AppComponent {}
