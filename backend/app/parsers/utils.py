import io

import pandas as pd

_EXCEL_EXTS = {".xlsx", ".xls"}


def read_tabular(content: bytes, filename: str) -> pd.DataFrame:
    """Read CSV, TSV, or Excel (xlsx/xls) bytes into a DataFrame.

    For Excel files, reads sheet 0.  For .xls (old binary BIFF format),
    xlrd must be installed; if it isn't, raises ValueError with instructions.
    For CSV/TSV, falls back to the other delimiter when the first attempt fails.
    """
    ext = ("." + filename.rsplit(".", 1)[-1].lower()) if "." in filename else ""

    if ext in _EXCEL_EXTS:
        engine = "openpyxl" if ext == ".xlsx" else None
        try:
            return pd.read_excel(io.BytesIO(content), sheet_name=0, engine=engine)
        except ImportError:
            raise ValueError(
                "Could not read .xls file — the 'xlrd' package is not installed. "
                "Open the file in Excel and re-save as .xlsx, then upload again."
            )
        except Exception as exc:
            raise ValueError(f"Could not parse Excel file: {exc}") from exc

    # CSV / TSV path
    sep = "\t" if filename.lower().endswith(".tsv") else ","
    try:
        return pd.read_csv(io.BytesIO(content), sep=sep)
    except pd.errors.EmptyDataError:
        raise
    except Exception:
        alt_sep = "\t" if sep == "," else ","
        try:
            return pd.read_csv(io.BytesIO(content), sep=alt_sep)
        except pd.errors.EmptyDataError:
            raise


def read_tabular_index0(content: bytes, filename: str) -> pd.DataFrame:
    """Like read_tabular but sets the first column as the DataFrame index.

    Used by raw_counts parser which needs index_col=0 semantics.
    """
    ext = ("." + filename.rsplit(".", 1)[-1].lower()) if "." in filename else ""

    if ext in _EXCEL_EXTS:
        engine = "openpyxl" if ext == ".xlsx" else None
        try:
            df = pd.read_excel(
                io.BytesIO(content), sheet_name=0, engine=engine, index_col=0
            )
            return df
        except ImportError:
            raise ValueError(
                "Could not read .xls file — the 'xlrd' package is not installed. "
                "Open the file in Excel and re-save as .xlsx, then upload again."
            )
        except Exception as exc:
            raise ValueError(f"Could not parse Excel file: {exc}") from exc

    sep = "\t" if (filename.endswith(".tsv") or b"\t" in content[:2000]) else ","
    try:
        return pd.read_csv(io.BytesIO(content), sep=sep, index_col=0)
    except Exception as exc:
        raise ValueError(f"Could not parse file: {exc}") from exc
