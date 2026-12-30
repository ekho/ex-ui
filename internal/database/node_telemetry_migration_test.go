package database

import (
	"testing"

	"github.com/mhsanaei/3x-ui/v3/internal/database/model"
)

func TestMigrateNodeHeartbeatColumns(t *testing.T) {
	initMigrateDB(t)
	tx := GetDB().Begin()
	if tx.Error != nil {
		t.Fatal(tx.Error)
	}
	t.Cleanup(func() { tx.Rollback() })
	node := model.Node{Name: "legacy", Address: "192.0.2.1", Port: 2053}
	if err := tx.Create(&node).Error; err != nil {
		t.Fatal(err)
	}
	for _, column := range []string{"telemetry", "product", "product_version", "revision"} {
		if err := tx.Exec("ALTER TABLE nodes DROP COLUMN " + column).Error; err != nil {
			t.Fatal(err)
		}
	}
	if err := migrateNodeHeartbeatColumns(tx); err != nil {
		t.Fatal(err)
	}
	var stored model.Node
	if err := tx.First(&stored, node.Id).Error; err != nil || stored.Product != "" || stored.ProductVersion != "" || stored.Revision != "" || stored.Telemetry != nil || stored.Name != node.Name {
		t.Fatalf("legacy row after migration: %+v, %v", stored, err)
	}
	sample := model.Node{Product: "ex-ui", ProductVersion: "0.1.0", Revision: "abc12345", Telemetry: &model.NodeTelemetry{SampledAt: 123, LogicalCores: new(8)}}
	if err := tx.Model(&stored).Updates(sample).Error; err != nil {
		t.Fatal(err)
	}
	if err := migrateNodeHeartbeatColumns(tx); err != nil {
		t.Fatal(err)
	}
	stored = model.Node{}
	if err := tx.First(&stored, node.Id).Error; err != nil ||
		stored.Product != sample.Product || stored.ProductVersion != sample.ProductVersion || stored.Revision != sample.Revision ||
		stored.Telemetry == nil || stored.Telemetry.LogicalCores == nil || *stored.Telemetry.LogicalCores != 8 {
		t.Fatalf("repeat migration lost saved data: %+v, %v", stored, err)
	}
}
