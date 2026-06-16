-- ENUM定義
CREATE TYPE auth_provider_type AS ENUM ('google', 'email');
CREATE TYPE event_source_type  AS ENUM ('manual', 'gmail', 'org_calendar', 'auto');
CREATE TYPE parsed_status_type AS ENUM ('pending', 'processing', 'done', 'error');
CREATE TYPE org_event_type     AS ENUM ('class', 'exam', 'holiday', 'event');
CREATE TYPE term_period_type   AS ENUM ('class', 'exam', 'holiday', 'vacation', 'other');
CREATE TYPE action_type_type   AS ENUM ('created', 'updated', 'deleted', 'completed', 'skipped');

-- users
CREATE TABLE users (
    id            uuid               PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    username      text               NOT NULL UNIQUE,
    auth_provider auth_provider_type NOT NULL DEFAULT 'email',
    created_at    timestamptz        NOT NULL DEFAULT now(),
    updated_at    timestamptz        NOT NULL DEFAULT now()
);
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
CREATE POLICY "users: 本人のみ参照" ON users FOR SELECT USING (auth.uid() = id);
CREATE POLICY "users: 本人のみ挿入" ON users FOR INSERT WITH CHECK (auth.uid() = id);
CREATE POLICY "users: 本人のみ更新" ON users FOR UPDATE USING (auth.uid() = id);

-- profiles
CREATE TABLE profiles (
    id            uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       uuid        NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    email         text        NOT NULL,
    display_name  text        NOT NULL DEFAULT '',
    avatar_url    text        NOT NULL DEFAULT '',
    created_at    timestamptz NOT NULL DEFAULT now(),
    updated_at    timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "profiles: 本人のみ参照" ON profiles FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "profiles: 本人のみ挿入" ON profiles FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "profiles: 本人のみ更新" ON profiles FOR UPDATE USING (auth.uid() = user_id);

-- org_calendars
CREATE TABLE org_calendars (
    id               uuid               PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id          uuid               NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    org_name         text               NOT NULL,
    org_type         text               NOT NULL DEFAULT 'other'
                                        CHECK (org_type IN ('university', 'company', 'other')),
    pdf_storage_path text               NOT NULL,
    parsed_status    parsed_status_type NOT NULL DEFAULT 'pending',
    error_message    text,
    parsed_at        timestamptz,
    target_year      int                NOT NULL,
    created_at       timestamptz        NOT NULL DEFAULT now(),
    updated_at       timestamptz        NOT NULL DEFAULT now()
);
CREATE INDEX idx_org_calendars_user ON org_calendars(user_id);
ALTER TABLE org_calendars ENABLE ROW LEVEL SECURITY;
CREATE POLICY "org_calendars: 本人のみ参照" ON org_calendars FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "org_calendars: 本人のみ挿入" ON org_calendars FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "org_calendars: 本人のみ更新" ON org_calendars FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "org_calendars: 本人のみ削除" ON org_calendars FOR DELETE USING (auth.uid() = user_id);

-- org_events
CREATE TABLE org_events (
    id          uuid           PRIMARY KEY DEFAULT gen_random_uuid(),
    calendar_id uuid           NOT NULL REFERENCES org_calendars(id) ON DELETE CASCADE,
    event_type  org_event_type NOT NULL,
    title       text           NOT NULL,
    start_date  date           NOT NULL,
    end_date    date           NOT NULL,
    created_at  timestamptz    NOT NULL DEFAULT now(),
    updated_at  timestamptz    NOT NULL DEFAULT now(),
    CONSTRAINT org_events_end_after_start CHECK (end_date >= start_date)
);
CREATE INDEX idx_org_events_calendar ON org_events(calendar_id, start_date);
ALTER TABLE org_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "org_events: 本人のみ参照" ON org_events FOR SELECT
    USING (EXISTS (SELECT 1 FROM org_calendars oc WHERE oc.id = org_events.calendar_id AND oc.user_id = auth.uid()));
CREATE POLICY "org_events: 本人のみ挿入" ON org_events FOR INSERT
    WITH CHECK (EXISTS (SELECT 1 FROM org_calendars oc WHERE oc.id = org_events.calendar_id AND oc.user_id = auth.uid()));
CREATE POLICY "org_events: 本人のみ更新" ON org_events FOR UPDATE
    USING (EXISTS (SELECT 1 FROM org_calendars oc WHERE oc.id = org_events.calendar_id AND oc.user_id = auth.uid()));
CREATE POLICY "org_events: 本人のみ削除" ON org_events FOR DELETE
    USING (EXISTS (SELECT 1 FROM org_calendars oc WHERE oc.id = org_events.calendar_id AND oc.user_id = auth.uid()));

-- term_periods
CREATE TABLE term_periods (
    id          uuid             PRIMARY KEY DEFAULT gen_random_uuid(),
    calendar_id uuid             NOT NULL REFERENCES org_calendars(id) ON DELETE CASCADE,
    period_type term_period_type NOT NULL,
    title       text             NOT NULL,
    start_date  date             NOT NULL,
    end_date    date             NOT NULL,
    created_at  timestamptz      NOT NULL DEFAULT now(),
    updated_at  timestamptz      NOT NULL DEFAULT now(),
    CONSTRAINT term_periods_end_after_start CHECK (end_date >= start_date)
);
CREATE INDEX idx_term_periods_calendar ON term_periods(calendar_id, start_date);
ALTER TABLE term_periods ENABLE ROW LEVEL SECURITY;
CREATE POLICY "term_periods: 本人のみ参照" ON term_periods FOR SELECT
    USING (EXISTS (SELECT 1 FROM org_calendars oc WHERE oc.id = term_periods.calendar_id AND oc.user_id = auth.uid()));
CREATE POLICY "term_periods: 本人のみ挿入" ON term_periods FOR INSERT
    WITH CHECK (EXISTS (SELECT 1 FROM org_calendars oc WHERE oc.id = term_periods.calendar_id AND oc.user_id = auth.uid()));
CREATE POLICY "term_periods: 本人のみ更新" ON term_periods FOR UPDATE
    USING (EXISTS (SELECT 1 FROM org_calendars oc WHERE oc.id = term_periods.calendar_id AND oc.user_id = auth.uid()));
CREATE POLICY "term_periods: 本人のみ削除" ON term_periods FOR DELETE
    USING (EXISTS (SELECT 1 FROM org_calendars oc WHERE oc.id = term_periods.calendar_id AND oc.user_id = auth.uid()));

-- events
CREATE TABLE events (
    id              uuid              PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         uuid              NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title           text              NOT NULL,
    memo            text              NOT NULL DEFAULT '',
    location        text              NOT NULL DEFAULT '',
    priority        int               NOT NULL DEFAULT 3 CHECK (priority BETWEEN 1 AND 5),
    category        text              NOT NULL DEFAULT '',
    start_at        timestamptz       NOT NULL,
    end_at          timestamptz       NOT NULL,
    is_all_day      boolean           NOT NULL DEFAULT false,
    is_recurring    boolean           NOT NULL DEFAULT false,
    recurrence_rule text,
    source          event_source_type NOT NULL DEFAULT 'manual',
    external_id     text,
    org_event_id    uuid REFERENCES org_events(id) ON DELETE SET NULL,
    created_at      timestamptz       NOT NULL DEFAULT now(),
    updated_at      timestamptz       NOT NULL DEFAULT now(),
    CONSTRAINT events_end_after_start    CHECK (end_at >= start_at),
    CONSTRAINT events_unique_external    UNIQUE (user_id, source, external_id),
    CONSTRAINT events_source_gmail       CHECK (source != 'gmail'        OR external_id  IS NOT NULL),
    CONSTRAINT events_source_org_cal     CHECK (source != 'org_calendar' OR org_event_id IS NOT NULL),
    CONSTRAINT events_org_event_source   CHECK (org_event_id IS NULL     OR source = 'org_calendar')
);
CREATE INDEX idx_events_user_start ON events(user_id, start_at);
CREATE INDEX idx_events_user_end   ON events(user_id, end_at);
CREATE INDEX idx_events_org_event  ON events(org_event_id) WHERE org_event_id IS NOT NULL;
ALTER TABLE events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "events: 本人のみ参照" ON events FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "events: 本人のみ挿入" ON events FOR INSERT
    WITH CHECK (
        auth.uid() = user_id
        AND (org_event_id IS NULL OR EXISTS (
        SELECT 1 FROM org_events oe
        JOIN org_calendars oc ON oc.id = oe.calendar_id
        WHERE oe.id = org_event_id AND oc.user_id = auth.uid()
        ))
    );
CREATE POLICY "events: 本人のみ更新" ON events FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (
        auth.uid() = user_id
        AND (org_event_id IS NULL OR EXISTS (
        SELECT 1 FROM org_events oe
        JOIN org_calendars oc ON oc.id = oe.calendar_id
        WHERE oe.id = org_event_id AND oc.user_id = auth.uid()
        ))
    );
CREATE POLICY "events: 本人のみ削除" ON events FOR DELETE USING (auth.uid() = user_id);

-- behavior_logs
CREATE TABLE behavior_logs (
    id          uuid             PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     uuid             NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    event_id    uuid             REFERENCES events(id) ON DELETE SET NULL,
    action_type action_type_type NOT NULL,
    action_at   timestamptz      NOT NULL DEFAULT now(),
    completed   boolean          NOT NULL DEFAULT false,
    updated_at  timestamptz      NOT NULL DEFAULT now()
);
CREATE INDEX idx_behavior_logs_user  ON behavior_logs(user_id, action_at);
CREATE INDEX idx_behavior_logs_event ON behavior_logs(event_id) WHERE event_id IS NOT NULL;
ALTER TABLE behavior_logs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "behavior_logs: 本人のみ参照" ON behavior_logs FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "behavior_logs: 本人のみ挿入" ON behavior_logs FOR INSERT
    WITH CHECK (
        auth.uid() = user_id
        AND (
        event_id IS NULL
        OR EXISTS (SELECT 1 FROM events e WHERE e.id = event_id AND e.user_id = auth.uid())
        )
    );
CREATE POLICY "behavior_logs: 本人のみ更新" ON behavior_logs FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (
        auth.uid() = user_id
        AND (
        event_id IS NULL
        OR EXISTS (SELECT 1 FROM events e WHERE e.id = event_id AND e.user_id = auth.uid())
        )
    );

-- updated_at トリガー
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_users_updated_at
    BEFORE UPDATE ON users FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_profiles_updated_at
    BEFORE UPDATE ON profiles FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_org_calendars_updated_at
    BEFORE UPDATE ON org_calendars FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_org_events_updated_at
    BEFORE UPDATE ON org_events FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_term_periods_updated_at
    BEFORE UPDATE ON term_periods FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_events_updated_at
    BEFORE UPDATE ON events FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_behavior_logs_updated_at
    BEFORE UPDATE ON behavior_logs FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- GiSTインデックス（将来適用用・現在コメントアウト）
-- CREATE EXTENSION IF NOT EXISTS btree_gist;
-- CREATE INDEX idx_events_user_period
--   ON events USING GIST (user_id, tstzrange(start_at, end_at));