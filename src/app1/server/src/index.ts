import express, { Request, Response, NextFunction } from "express";
import helmet from "helmet";
import multer from "multer";
import path from "path";
import { DefaultAzureCredential } from "@azure/identity";
import {
  BlobServiceClient,
  StorageSharedKeyCredential,
} from "@azure/storage-blob";

const app = express();
const PORT = parseInt(process.env.PORT || "3000", 10);

// ---------------------------------------------------------------------------
// Azure Storage configuration
// ---------------------------------------------------------------------------
const STORAGE_ACCOUNT_NAME = process.env.AZURE_STORAGE_ACCOUNT_NAME || "";
const STORAGE_CONTAINER = process.env.AZURE_STORAGE_CONTAINER || "cxdrops";

function getBlobServiceClient(): BlobServiceClient {
  const accountUrl = `https://${STORAGE_ACCOUNT_NAME}.blob.core.windows.net`;
  // Use Managed Identity in AKS; falls back to CLI / env credentials locally
  const credential = new DefaultAzureCredential();
  return new BlobServiceClient(accountUrl, credential);
}

// ---------------------------------------------------------------------------
// Multer — in-memory buffer, max 50 MB, allowed extensions only
// ---------------------------------------------------------------------------
const ALLOWED_EXTENSIONS = new Set([".pdf", ".doc", ".docx", ".txt", ".csv", ".json"]);
const MAX_FILE_SIZE = 50 * 1024 * 1024; // 50 MB

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: MAX_FILE_SIZE },
  fileFilter: (_req, file, cb) => {
    const ext = path.extname(file.originalname).toLowerCase();
    if (!ALLOWED_EXTENSIONS.has(ext)) {
      return cb(new Error(`File type ${ext} is not allowed`));
    }
    cb(null, true);
  },
});

// ---------------------------------------------------------------------------
// Middleware
// ---------------------------------------------------------------------------
app.use(helmet());
app.use(express.json());

// Serve Angular static build
const webDist = path.join(__dirname, "..", "..", "web-dist");
app.use(express.static(webDist));

// ---------------------------------------------------------------------------
// Routes
// ---------------------------------------------------------------------------
app.get("/api/health", (_req: Request, res: Response) => {
  res.json({ status: "healthy", service: "app1-upload" });
});

app.post(
  "/api/upload",
  upload.array("files", 10),
  async (req: Request, res: Response, next: NextFunction) => {
    try {
      const files = req.files as Express.Multer.File[] | undefined;
      if (!files || files.length === 0) {
        res.status(400).json({ error: "No files provided" });
        return;
      }

      if (!STORAGE_ACCOUNT_NAME) {
        res
          .status(500)
          .json({ error: "AZURE_STORAGE_ACCOUNT_NAME is not configured" });
        return;
      }

      const blobService = getBlobServiceClient();
      const containerClient = blobService.getContainerClient(STORAGE_CONTAINER);
      await containerClient.createIfNotExists();

      const results: { name: string; url: string }[] = [];

      for (const file of files) {
        // Sanitize filename: strip path traversal, keep basename only
        const safeName = path.basename(file.originalname).replace(/[^a-zA-Z0-9._-]/g, "_");
        const timestamp = Date.now();
        const blobName = `${timestamp}-${safeName}`;

        const blockBlob = containerClient.getBlockBlobClient(blobName);
        await blockBlob.uploadData(file.buffer, {
          blobHTTPHeaders: { blobContentType: file.mimetype },
        });

        results.push({ name: safeName, url: blockBlob.url });
      }

      res.json({ uploaded: results });
    } catch (err) {
      next(err);
    }
  }
);

// Angular SPA fallback — all non-API routes serve index.html
app.get(/^\/(?!api\/).*/, (_req: Request, res: Response) => {
  res.sendFile(path.join(webDist, "index.html"));
});

// Global error handler
app.use((err: Error, _req: Request, res: Response, _next: NextFunction) => {
  console.error("[ERROR]", err.message);
  res.status(500).json({ error: err.message || "Internal server error" });
});

app.listen(PORT, "0.0.0.0", () => {
  console.log(`app1-upload listening on port ${PORT}`);
});
