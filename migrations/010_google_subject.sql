-- Only a verified Google subject may resume its own federated account.
-- Existing password accounts require an explicit account-linking flow.
ALTER TABLE identity.users ADD COLUMN google_subject varchar(255) UNIQUE;
