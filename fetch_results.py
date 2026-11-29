import os
import re
import io
from datetime import datetime, timezone, timedelta
import requests
from bs4 import BeautifulSoup
from pypdf import PdfReader

SUPABASE_URL = os.environ["SUPABASE_URL"]
SUPABASE_SERVICE_KEY = os.environ["SUPABASE_SERVICE_KEY"]

IST = timezone(timedelta(hours=5, minutes=30))
now_ist = datetime.now(IST)
today_str = now_ist.strftime("%Y-%m-%d")

def get_current_draw_slot():
    hour = now_ist.hour
    if 13 <= hour < 18:
        return "1PM"
    elif 18 <= hour < 20:
        return "6PM"
    else:
        return "8PM"

def extract_numbers_from_text(text, draw_date, draw_time):
    records = []
    first_prize_matches = re.findall(r"\b(\d{2}[A-Z]\s?\d{5})\b", text)
    for fp in set(first_prize_matches):
        clean_fp = re.sub(r"\s+", " ", fp.strip())
        digits_only = re.sub(r"\D", "", clean_fp)
        records.append({
            "draw_date": draw_date,
            "draw_time": draw_time,
            "draw_name": f"Dear {draw_time} Draw",
            "prize_rank": "1st",
            "full_number": clean_fp,
            "last_4_digits": digits_only[-4:]
        })

    sections = re.split(r"(2nd\s*Prize|3rd\s*Prize|4th\s*Prize|5th\s*Prize)", text, flags=re.IGNORECASE)
    current_rank = "5th"
    
    for part in sections:
        lower = part.lower()
        if "2nd" in lower:
            current_rank = "2nd"
        elif "3rd" in lower:
            current_rank = "3rd"
        elif "4th" in lower:
            current_rank = "4th"
        elif "5th" in lower:
            current_rank = "5th"
        else:
            four_digits = re.findall(r"\b(\d{4})\b", part)
            for num in set(four_digits):
                if num in ["2025", "2026", "2027"]:
                    continue
                records.append({
                    "draw_date": draw_date,
                    "draw_time": draw_time,
                    "draw_name": f"Dear {draw_time} Draw",
                    "prize_rank": current_rank,
                    "full_number": num,
                    "last_4_digits": num
                })
    return records

def fetch_and_upload():
    draw_time = get_current_draw_slot()
    base_url = "http://www.nagalandlotteries.com"
    headers = {"User-Agent": "Mozilla/5.0"}

    resp = requests.get(base_url, headers=headers, timeout=20)
    soup = BeautifulSoup(resp.text, "html.parser")

    pdf_links = [
        a["href"] for a in soup.find_all("a", href=True)
        if a["href"].lower().endswith(".pdf")
    ]

    if not pdf_links:
        print("No PDF links found on page.")
        return

    latest_pdf_url = pdf_links[0]
    if not latest_pdf_url.startswith("http"):
        latest_pdf_url = f"{base_url}/{latest_pdf_url.lstrip('/')}"

    pdf_resp = requests.get(latest_pdf_url, headers=headers, timeout=25)
    reader = PdfReader(io.BytesIO(pdf_resp.content))
    full_text = "\n".join(page.extract_text() or "" for page in reader.pages)

    records = extract_numbers_from_text(full_text, today_str, draw_time)
    if not records:
        print("No lottery numbers parsed.")
        return

    api_endpoint = f"{SUPABASE_URL}/rest/v1/lottery_results"
    sb_headers = {
        "apikey": SUPABASE_SERVICE_KEY,
        "Authorization": f"Bearer {SUPABASE_SERVICE_KEY}",
        "Content-Type": "application/json",
        "Prefer": "resolution=ignore-duplicates"
    }

    r = requests.post(api_endpoint, json=records, headers=sb_headers, timeout=20)
    print(f"Uploaded {len(records)} rows for {today_str} ({draw_time}). Status: {r.status_code}")

if __name__ == "__main__":
    fetch_and_upload()
