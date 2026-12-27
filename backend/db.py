"""MySQL connection and transaction helpers shared by the API and launcher."""
import hashlib
import os

import mysql.connector
from mysql.connector.constants import ClientFlag


def connect(*, server_only=False):
    """Connect to the running MySQL server; credentials stay in the environment."""
    settings = dict(
        host=os.getenv("DB_HOST", "127.0.0.1"),
        port=int(os.getenv("DB_PORT", "3306")),
        user=os.getenv("DB_USER", "root"),
        password=os.getenv("DB_PASSWORD", ""),
        charset="utf8mb4",
        use_unicode=True,
        connection_timeout=5,
        autocommit=False,
        client_flags=[ClientFlag.FOUND_ROWS],
        # Pure Python mode also works without a platform-specific connector DLL.
        use_pure=True,
    )
    if not server_only:
        settings["database"] = os.getenv("DB_NAME", "docflow_ai")
    db = mysql.connector.connect(**settings)
    try:
        with db.cursor(buffered=True) as cur:
            cur.execute("SET SESSION time_zone = '+02:00'")
            cur.execute("SET SESSION group_concat_max_len = 1048576")
            cur.execute("SET SESSION sql_mode = 'STRICT_TRANS_TABLES,ONLY_FULL_GROUP_BY,NO_ENGINE_SUBSTITUTION,ERROR_FOR_DIVISION_BY_ZERO'")
        return db
    except Exception:
        db.close()
        raise


def acquire_write_lock(cur):
    """Serialize this app's writes to preserve multi-row classroom rules."""
    name = "docflow:" + hashlib.sha256(os.getenv("DB_NAME", "docflow_ai").encode()).hexdigest()[:48]
    cur.execute("SELECT GET_LOCK(%s, 10) AS acquired", (name,))
    result = cur.fetchone()
    return result["acquired"] == 1


def validate(cur):
    """MySQL does not have deferred constraints; the schema provides this procedure."""
    cur.execute("CALL validate_deferred_constraints()")
    while cur.nextset():
        if cur.with_rows:
            cur.fetchall()
