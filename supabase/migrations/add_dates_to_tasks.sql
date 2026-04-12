-- Migration to add start and due date bounds securely onto the operational Tasks table.
ALTER TABLE tasks
ADD COLUMN start_date TIMESTAMPTZ,
ADD COLUMN due_date TIMESTAMPTZ;

-- Maintain index lookups locally for date proximity filters later
CREATE INDEX idx_tasks_due_date ON tasks(due_date);
