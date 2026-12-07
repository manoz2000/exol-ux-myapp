import path from 'node:path';
import fs from 'node:fs';

// Copy migrations from core
async function copyMigrationsFromCore() {
  const targetDir = path.join(process.cwd(), 'migrations');
  const coreMigrationsDir = path.join(process.cwd(), 'node_modules', '@wayvo-ai', 'core', 'migrations');

  // Check if core migrations directory exists
  if (!fs.existsSync(coreMigrationsDir)) {
    console.warn('⚠ Skipping migration copy: @wayvo-ai/core migrations directory not found');
    return { copied: [], skipped: [], errors: [] };
  }

  const copied = [];
  const skipped = [];
  const errors = [];

  try {
    // Ensure target directory exists
    await fs.promises.mkdir(targetDir, { recursive: true });

    // Read all migration files from core
    const files = (await fs.promises.readdir(coreMigrationsDir)).filter(
      (file) => !file.startsWith('.') && file.endsWith('.sql'),
    );

    for (const file of files) {
      const sourcePath = path.join(coreMigrationsDir, file);
      const targetPath = path.join(targetDir, file);

      try {
        // Check if file already exists
        const exists = fs.existsSync(targetPath);
        if (exists) {
          skipped.push(file);
          continue;
        }

        // Copy the file
        await fs.promises.copyFile(sourcePath, targetPath);
        copied.push(file);
      } catch (error) {
        errors.push(`${file}: ${error instanceof Error ? error.message : String(error)}`);
      }
    }
  } catch (error) {
    throw new Error(`Failed to copy migrations: ${error instanceof Error ? error.message : String(error)}`);
  }

  return { copied, skipped, errors };
}

// Execute the copy
try {
  const result = await copyMigrationsFromCore();

  if (result.copied.length > 0) {
    console.info(`✔ Copied ${result.copied.length} migrations`);
  }
  if (result.errors.length > 0) {
    console.error('✖ Errors copying migrations:', result.errors);
    process.exit(1);
  }
} catch (error) {
  const errorMessage = error instanceof Error ? error.message : String(error);
  console.error('✖ Failed to copy migrations:', errorMessage);
  process.exit(1);
}
