# PostgreSQL での定義

SKILL.md の規則を PostgreSQL で満たすときの型と関数。

## タイムゾーン付きの日時（規則5・6）

- 型は `timestamptz`（`timestamp with time zone`）にする。
- 作成日時・更新日時のデフォルトは `statement_timestamp()` にする。

```sql
created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
updated_at timestamptz NOT NULL DEFAULT statement_timestamp()
```

## Enum（規則7）

```sql
CREATE TYPE enum_car_type AS ENUM ('SMALL_TRUCK', 'LARGE_TRUCK');
```

## 多対多の対応と外部キーのインデックス（規則11・12）

- PostgreSQL は外部キー制約からインデックスを自動で作らない。`CREATE INDEX` を書く。

```sql
CREATE TABLE user_department_mappings (
  user_id       bigint      NOT NULL REFERENCES users (user_id),
  department_id bigint      NOT NULL REFERENCES departments (department_id),
  created_at    timestamptz NOT NULL DEFAULT statement_timestamp(),
  PRIMARY KEY (user_id, department_id)
);

-- user_id は主キーの先頭のカラムなので、インデックスを追加しない
CREATE INDEX ON user_department_mappings (department_id);
```
