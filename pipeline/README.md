# Pipeline

**Use a dedicated, empty database.** Loading drops and recreates the eight Olist tables. The loader checks for existing tables before making changes. Use `--replace-tables` to explicitly allow a reload.

Run on PostgreSQL with Python and `psycopg2`. Chart generation also requires `pandas` and `matplotlib`.

```bash
DATABASE_URL=postgresql://user:pass@host/dbname python3 pipeline/run_all.py --data-dir /path/to/olist_csvs
```

The pipeline loads the Olist CSVs using [schema.sql](schema.sql), runs the numbered SQL files from `00` through `07`, and runs [readme_evidence.sql](readme_evidence.sql). It saves one CSV per result set plus `MANIFEST.csv`, which records query timings and whether a result was truncated. The source files can use either the original Olist filenames or the short table names.

- `--skip-load` reuses tables in the supplied database.
- `--replace-tables` allows the loader to replace existing Olist tables.
- `--charts` regenerates the four original scripted charts and the distance chart from the saved results.

I used the public Olist mirror to generate the committed CSVs. In [RESULTS.md](../RESULTS.md), I describe how the results compare with the earlier outputs and list the metrics that support the README. [Olist CSV mirror](https://github.com/HariBabu0923/Olist-Brazilian-E-Commerce-Analysis-Project/tree/main/dataset/raw)
