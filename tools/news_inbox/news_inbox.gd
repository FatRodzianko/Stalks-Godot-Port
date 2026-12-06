class_name NewsInbox
extends RefCounted
## The names the remote news editor shares (decisions.md D356): where the
## lines written from a phone go, how their ids are marked, and what a request
## may say. docs/development.md, "Writing news from a phone", explains the
## whole tool; this file only holds its fixed values.
##
## **Why a book of its own.** Most new lines would route to `market.tres`
## (`NewsBookRouter`), which is often changed and uncommitted on the PC. A
## remote commit to it would block every `git pull`. `news_inbox.tres` is only
## ever written remotely, so a pull always goes through; the News Flow tab's
## **File away** button later moves its lines into the books the router names.


## The book every remotely written line goes into.
const BOOK_FILE: String = NewsBookRouter.INBOX_BOOK
const BOOK_PATH: String = "res://src/data/news/news_inbox.tres"

## Put between an id's prefix and its number (`NewsIdMaker.next_id`):
## `mkt_bear_crash_p1`.
const ID_MARKER: String = "p"

## The longest text or headline a request may carry, in characters.
const MAX_TEXT: int = 1000


## True when `path` is the inbox book.
static func is_inbox(path: String) -> bool:
	return path.get_file() == BOOK_FILE
