// Copyright 2025 StreamNative
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

package admin

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"reflect"
	"testing"
)

func TestTopicPermissionMixedRoles(t *testing.T) {
	const (
		topic        = "persistent://tenant/namespace/topic"
		role         = "arn:aws:iam::123456789012:role/example/reader"
		ordinaryPath = "/admin/v2/persistent/tenant/namespace/topic/permissions/reader"
	)
	type request struct{ method, path, body string }
	expected := []request{
		{http.MethodPost, "/admin/v2/namespaces/grantPermissionsOnTopics", `[{"topic":"` + topic + `","role":"` + role + `","actions":["consume"]}]`},
		{http.MethodPost, ordinaryPath, `["consume"]`},
		{http.MethodPost, "/admin/v2/namespaces/revokePermissionsOnTopics", `[{"topic":"` + topic + `","role":"` + role + `"}]`},
		{http.MethodDelete, ordinaryPath, ""},
	}
	requests := make(chan request, len(expected))
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer synthetic-token" {
			t.Error("request did not use the configured token")
		}
		body, err := io.ReadAll(r.Body)
		if err != nil {
			t.Errorf("read request body: %v", err)
		}
		select {
		case requests <- request{r.Method, r.URL.Path, string(body)}:
		default:
			t.Error("unexpected extra request")
		}
		w.WriteHeader(http.StatusNoContent)
	}))
	defer server.Close()

	client, err := NewPulsarAdmin(PulsarAdminConfig{WebServiceURL: server.URL, Token: "synthetic-token"})
	if err != nil {
		t.Fatal(err)
	}
	permission := &TopicPermission{ResourceName: topic, Roles: []string{role, "reader"}, Actions: []string{"consume"}}
	if err := client.GrantPermissions(permission); err != nil {
		t.Fatalf("grant permissions: %v", err)
	}
	if err := client.RevokePermissions(permission); err != nil {
		t.Fatalf("revoke permissions: %v", err)
	}
	if len(requests) != len(expected) {
		t.Fatalf("got %d requests, want %d", len(requests), len(expected))
	}
	for _, want := range expected {
		got := <-requests
		if got.method != want.method || got.path != want.path {
			t.Errorf("got %s %s, want %s %s", got.method, got.path, want.method, want.path)
		}
		if want.body == "" {
			if got.body != "" {
				t.Errorf("expected empty request body, got %q", got.body)
			}
		} else {
			// Compare JSON values without relying on object field order.
			assertJSONEqual(t, want.body, got.body)
		}
	}
}

func assertJSONEqual(t *testing.T, want, got string) {
	t.Helper()
	var wantValue, gotValue any
	if err := json.Unmarshal([]byte(want), &wantValue); err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal([]byte(got), &gotValue); err != nil {
		t.Fatalf("invalid JSON body %q: %v", got, err)
	}
	if !reflect.DeepEqual(wantValue, gotValue) {
		t.Errorf("got body %s, want %s", got, want)
	}
}
