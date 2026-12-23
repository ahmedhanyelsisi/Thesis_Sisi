"""Shrink MAIN.pdf below GitHub's 100 MB limit: python shrink_pdf.py [MAIN.pdf]   (needs: pip install pymupdf)

MATLAB writes curve points with 8 decimals. This rounds them to 2 decimals (0.01 pt or finer on the page)
and merges duplicate fonts. Text, images and links are not touched. Run it after the last LaTeX build.
"""
import os
import re
import sys
from multiprocessing import Pool

import pymupdf

PATH_OP = re.compile(rb"^[-\d. ]+ (?:m|l|c|v|y|re)$", re.M)
LONG_NUMBER = re.compile(rb"-?\d*\.\d{3,}")


def round_number(m):
    return (b"%.2f" % float(m[0])).rstrip(b"0").rstrip(b".")


def round_paths(stream):
    return PATH_OP.sub(lambda m: LONG_NUMBER.sub(round_number, m[0]), stream)


assert round_paths(b"1.23456 -0.00012 l\n0.123456 0 0 1 5 5 cm\n") == b"1.23 -0 l\n0.123456 0 0 1 5 5 cm\n"

if __name__ == "__main__":
    path = sys.argv[1] if len(sys.argv) > 1 else "MAIN.pdf"
    doc = pymupdf.open(path)
    assert len(doc) > 0, f"{path} has no pages: is LaTeX still writing it?"
    forms = [x for x in range(1, doc.xref_length())
             if doc.xref_is_stream(x) and doc.xref_get_key(x, "Subtype")[1] == "/Form"]
    with Pool(min(4, os.cpu_count())) as pool:
        for xref, stream in zip(forms, pool.imap(round_paths, map(doc.xref_stream, forms))):
            doc.update_stream(xref, stream)
    tmp = path + ".tmp"
    doc.save(tmp, garbage=4, deflate=True, use_objstms=1)
    doc.close()
    before = os.path.getsize(path)
    os.replace(tmp, path)
    print(f"{path}: {before / 1e6:.1f} MB -> {os.path.getsize(path) / 1e6:.1f} MB")
