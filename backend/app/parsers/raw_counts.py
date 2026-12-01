import pandas as pd

from .utils import read_tabular_index0


class RawCountsParseError(Exception):
    pass


def parse_raw_counts_matrix(
    contents: bytes, filename: str = ""
) -> tuple[pd.DataFrame, pd.Series | None]:
    """Parse a gene × sample raw counts matrix (CSV, TSV, or Excel).

    First column must be Ensembl gene IDs. If a 'Length' column is present it
    is extracted and returned as a Series (index=gene_ids, name='length') for
    FPKM computation; it is not included in the counts DataFrame.

    Returns (counts_df, gene_lengths_or_None).
    """
    try:
        df = read_tabular_index0(contents, filename)
    except Exception as e:
        raise RawCountsParseError(f"Could not parse file: {e}")

    if df.empty:
        raise RawCountsParseError("File is empty or has no data rows")

    gene_lengths: pd.Series | None = None
    if "Length" in df.columns:
        try:
            gene_lengths = pd.to_numeric(df["Length"], errors="raise").rename("length")
        except Exception:
            gene_lengths = None
        df = df.drop(columns=["Length"])

    if df.shape[1] < 2:
        raise RawCountsParseError(
            f"Matrix has only {df.shape[1]} sample column(s); at least 2 required"
        )

    try:
        df = df.apply(pd.to_numeric, errors="raise")
    except Exception:
        raise RawCountsParseError("Non-numeric values found in counts matrix")

    if (df < 0).any().any():
        raise RawCountsParseError("Negative values found in counts matrix")

    return df, gene_lengths
