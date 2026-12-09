package test

import (
	"os"
	"strings"
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/assert"
)

func TestTerraformExample(t *testing.T) {
	// Arrange
	terraformOptions := &terraform.Options{
		TerraformDir: "../example/.",
	}
	defer terraform.Destroy(t, terraformOptions)

	// Act
	terraform.InitAndApply(t, terraformOptions)

	// Assert
	assert := assert.New(t)

	outputValue := terraform.Output(t, terraformOptions, "output_name")
	assert.NotNil(outputValue)
	assert.Equal("output_value", outputValue)
}

// Every example must init and validate against the module.
// No AWS credentials needed.
func TestExamplesValidate(t *testing.T) {
	t.Parallel()

	examples := []string{
		"../example/.",
		"../examples/central-hub",
		"../examples/spoke",
	}

	for _, dir := range examples {
		dir := dir
		t.Run(dir, func(t *testing.T) {
			t.Parallel()

			opts := terraform.WithDefaultRetryableErrors(t, &terraform.Options{
				TerraformDir: dir,
			})

			terraform.InitAndValidate(t, opts)
		})
	}
}

// Runs the native `terraform test` suites (mocked AWS provider) for the root
// module and the spoke-attachment submodule. These plan every usage mode:
// standalone hub, inspection routing, existing gateway, cross-account
// source/target, appliance mode and spoke attachments.
// No AWS credentials needed. Requires Terraform >= 1.11.
func TestModuleUnit(t *testing.T) {
	t.Parallel()

	modules := []string{
		"..",
		"../modules/spoke-attachment",
	}

	for _, dir := range modules {
		dir := dir
		t.Run(dir, func(t *testing.T) {
			t.Parallel()

			opts := terraform.WithDefaultRetryableErrors(t, &terraform.Options{
				TerraformDir: dir,
			})

			terraform.Init(t, opts)
			out := terraform.RunTerraformCommand(t, opts, "test", "-no-color")

			assert.Contains(t, out, "Success!")
			assert.Contains(t, out, " 0 failed")
		})
	}
}

// Applies the central-hub example as a standalone hub (Transit Gateway and
// the two custom route tables, no VPCs or RAM principals) in a real AWS
// account, then destroys it.
// Creates billable resources: runs only when RUN_AWS_APPLY_TESTS=true and
// AWS credentials are configured.
func TestCentralHubApply(t *testing.T) {
	if os.Getenv("RUN_AWS_APPLY_TESTS") != "true" {
		t.Skip("set RUN_AWS_APPLY_TESTS=true to apply against a real AWS account")
	}

	opts := terraform.WithDefaultRetryableErrors(t, &terraform.Options{
		TerraformDir: "../examples/central-hub",
		Vars: map[string]interface{}{
			"project_name":      "terratest-arc-tgw",
			"spoke_account_ids": map[string]string{},
		},
	})
	defer terraform.Destroy(t, opts)

	terraform.InitAndApply(t, opts)

	tgwID := terraform.Output(t, opts, "transit_gateway_id")
	assert.True(t, strings.HasPrefix(tgwID, "tgw-"), "unexpected transit_gateway_id %q", tgwID)

	routeTables := terraform.OutputMap(t, opts, "route_table_ids")
	assert.Len(t, routeTables, 2)
	assert.Contains(t, routeTables, "pre-inspection")
	assert.Contains(t, routeTables, "post-inspection")
	for name, id := range routeTables {
		assert.True(t, strings.HasPrefix(id, "tgw-rtb-"), "route table %s has unexpected id %q", name, id)
	}

	// Idempotency: a second plan must show no changes.
	exitCode := terraform.PlanExitCode(t, opts)
	assert.Equal(t, 0, exitCode, "plan after apply should have no changes")
}
