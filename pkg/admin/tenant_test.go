// Copyright 2026 StreamNative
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
	"net/http"
	"net/http/httptest"
	"slices"
	"testing"
)

func TestApplyTenantUpdate(t *testing.T) {
	for _, tc := range []struct {
		status  int
		methods []string
	}{
		{http.StatusNoContent, []string{http.MethodPost}},
		{http.StatusNotFound, []string{http.MethodPost, http.MethodPut}},
		{http.StatusForbidden, []string{http.MethodPost}},
	} {
		t.Run(http.StatusText(tc.status), func(t *testing.T) {
			var methods []string
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				methods = append(methods, r.Method)
				if r.Method == http.MethodPost {
					w.WriteHeader(tc.status)
					return
				}
				w.WriteHeader(http.StatusNoContent)
			}))
			defer server.Close()

			client, err := NewPulsarAdmin(PulsarAdminConfig{WebServiceURL: server.URL})
			if err != nil {
				t.Fatal(err)
			}
			err = client.ApplyTenant("example", &TenantParams{AllowedClusters: []string{"standalone"}, Changed: true})
			if tc.status == http.StatusForbidden {
				if !IsPermissionDenied(err) {
					t.Fatalf("expected permission denied, got %v", err)
				}
			} else if err != nil {
				t.Fatal(err)
			}
			if !slices.Equal(methods, tc.methods) {
				t.Fatalf("got %v, want %v", methods, tc.methods)
			}
		})
	}
}
