import { Component } from "@angular/core";
import { RouterOutlet } from "@angular/router";

@Component({
  selector: "app-root",
  standalone: true,
  imports: [RouterOutlet],
  template: `
    <header class="app-header">
      <h1>Document Upload</h1>
    </header>
    <main>
      <router-outlet />
    </main>
  `,
  styles: [`
    .app-header {
      background: #0078d4;
      color: #fff;
      padding: 16px 24px;
    }
    .app-header h1 {
      margin: 0;
      font-size: 1.25rem;
      font-weight: 600;
    }
    main {
      max-width: 720px;
      margin: 32px auto;
      padding: 0 16px;
    }
  `],
})
export class AppComponent {}
