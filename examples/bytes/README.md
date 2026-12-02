# Native ABI example

The bytes transform exercises borrowed input and owned output. The mixed scalar
probe returns six inputs through typed output pointers to exercise the generated
fixed-width C and .NET declarations. Both hosts check integer limits, floating
point precision, signed zeros, infinity, NaN, and output clearing when a required
output pointer is null.

From the repository root, run the focused example with the SDK verification command.

    python3 scripts/sdk.py verify --example bytes
