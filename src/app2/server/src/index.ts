import express, { Request, Response, NextFunction } from "express";
import helmet from "helmet";
import path from "path";
import { DefaultAzureCredential, getBearerTokenProvider } from "@azure/identity";
import { AzureOpenAI } from "openai";
import pg from "pg";
import pgvector from "pgvector/pg";

const app = express();
const PORT = parseInt(process.env.PORT || "3000", 10);

// ---------------------------------------------------------------------------
// Azure OpenAI configuration
// ---------------------------------------------------------------------------
const AZURE_OPENAI_ENDPOINT = process.env.AZURE_OPENAI_ENDPOINT || "";
const AZURE_OPENAI_DEPLOYMENT = process.env.AZURE_OPENAI_DEPLOYMENT || "gpt-4o";
const AZURE_OPENAI_EMBEDDING_DEPLOYMENT =
  process.env.AZURE_OPENAI_EMBEDDING_DEPLOYMENT || "text-embedding-ada-002";
const AZURE_OPENAI_API_VERSION = process.env.AZURE_OPENAI_API_VERSION || "2024-10-21";

// ---------------------------------------------------------------------------
// PostgreSQL configuration
// ---------------------------------------------------------------------------
const PG_HOST = process.env.PGHOST || "";
const PG_PORT = parseInt(process.env.PGPORT || "5432", 10);
const PG_DATABASE = process.env.PGDATABASE || "chatbot";
const PG_USER = process.env.PGUSER || "";
const PG_PASSWORD = process.env.PGPASSWORD || "";
const PG_SSL = process.env.PGSSL !== "false";

// ---------------------------------------------------------------------------
// System prompt — constrains responses to vectorDB data only
// ---------------------------------------------------------------------------
const SYSTEM_PROMPT = `You are a helpful assistant. You MUST only answer questions using the context provided below.
If the context does not contain enough information to answer the question, say
"I don't have enough information to answer that question." Do NOT fabricate answers.

Context:
{{CONTEXT}}`;

// ---------------------------------------------------------------------------
// Lazy-init singletons
// ---------------------------------------------------------------------------
let openaiClient: AzureOpenAI | null = null;
let pgPool: pg.Pool | null = null;

function getOpenAIClient(): AzureOpenAI {
  if (!openaiClient) {
    const credential = new DefaultAzureCredential();
    const scope = "https://cognitiveservices.azure.com/.default";
    const azureADTokenProvider = getBearerTokenProvider(credential, scope);
    openaiClient = new AzureOpenAI({
      azureADTokenProvider,
      endpoint: AZURE_OPENAI_ENDPOINT,
      apiVersion: AZURE_OPENAI_API_VERSION,
    });
  }
  return openaiClient;
}

function getPgPool(): pg.Pool {
  if (!pgPool) {
    pgPool = new pg.Pool({
      host: PG_HOST,
      port: PG_PORT,
      database: PG_DATABASE,
      user: PG_USER,
      password: PG_PASSWORD,
      ssl: PG_SSL ? { rejectUnauthorized: true } : false,
      max: 10,
    });
  }
  return pgPool;
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
async function getEmbedding(text: string): Promise<number[]> {
  const client = getOpenAIClient();
  const response = await client.embeddings.create({
    model: AZURE_OPENAI_EMBEDDING_DEPLOYMENT,
    input: text,
  });
  return response.data[0].embedding;
}

async function searchContext(embedding: number[], topK = 5): Promise<string> {
  const pool = getPgPool();
  // pgvector cosine similarity search — requires the "documents" table with
  // columns: id (serial), content (text), embedding (vector)
  const result = await pool.query(
    `SELECT content, 1 - (embedding <=> $1::vector) AS similarity
     FROM documents
     ORDER BY embedding <=> $1::vector
     LIMIT $2`,
    [pgvector.toSql(embedding), topK]
  );
  return result.rows.map((r: { content: string }) => r.content).join("\n\n---\n\n");
}

// ---------------------------------------------------------------------------
// Middleware
// ---------------------------------------------------------------------------
app.use(helmet());
app.use(express.json({ limit: "16kb" }));

// Serve Angular static build
const webDist = path.join(__dirname, "..", "..", "web-dist");
app.use(express.static(webDist));

// ---------------------------------------------------------------------------
// Routes
// ---------------------------------------------------------------------------
app.get("/api/health", (_req: Request, res: Response) => {
  res.json({ status: "healthy", service: "app2-chat" });
});

interface ChatRequestBody {
  message: string;
}

app.post("/api/chat", async (req: Request, res: Response, next: NextFunction) => {
  try {
    const { message } = req.body as ChatRequestBody;

    if (!message || typeof message !== "string" || message.trim().length === 0) {
      res.status(400).json({ error: "message is required" });
      return;
    }

    // Truncate input to prevent abuse
    const trimmed = message.trim().slice(0, 2000);

    // 1. Generate embedding for the user query
    const embedding = await getEmbedding(trimmed);

    // 2. Retrieve relevant documents from PostgreSQL pgVector
    const context = await searchContext(embedding);

    // 3. Build prompt with retrieved context
    const systemMessage = SYSTEM_PROMPT.replace("{{CONTEXT}}", context || "(No relevant documents found)");

    // 4. Call Azure OpenAI chat completion
    const client = getOpenAIClient();
    const completion = await client.chat.completions.create({
      model: AZURE_OPENAI_DEPLOYMENT,
      messages: [
        { role: "system", content: systemMessage },
        { role: "user", content: trimmed },
      ],
      max_tokens: 1024,
      temperature: 0.3,
    });

    const reply = completion.choices[0]?.message?.content ?? "No response generated.";

    res.json({ reply });
  } catch (err) {
    next(err);
  }
});

// Angular SPA fallback
app.get(/^\/(?!api\/).*/, (_req: Request, res: Response) => {
  res.sendFile(path.join(webDist, "index.html"));
});

// Global error handler
app.use((err: Error, _req: Request, res: Response, _next: NextFunction) => {
  console.error("[ERROR]", err.message);
  res.status(500).json({ error: "Internal server error" });
});

app.listen(PORT, "0.0.0.0", () => {
  console.log(`app2-chat listening on port ${PORT}`);
});
