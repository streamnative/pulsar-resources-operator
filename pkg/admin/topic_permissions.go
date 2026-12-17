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
	"fmt"
	"net/http"

	"github.com/apache/pulsar-client-go/pulsaradmin/pkg/admin"
	"github.com/apache/pulsar-client-go/pulsaradmin/pkg/admin/auth"
	"github.com/apache/pulsar-client-go/pulsaradmin/pkg/admin/config"
	"github.com/apache/pulsar-client-go/pulsaradmin/pkg/rest"
	"github.com/apache/pulsar-client-go/pulsaradmin/pkg/utils"
)

type topicPermissionsClient struct {
	admin.Client
	rest *rest.Client
}

func newTopicPermissionsClient(cfg *config.Config, provider auth.Provider) (admin.Client, error) {
	client, err := admin.NewPulsarClientWithAuthProvider(cfg, provider)
	if err != nil {
		return nil, err
	}
	return &topicPermissionsClient{
		Client: client,
		rest: &rest.Client{
			ServiceURL:  cfg.WebServiceURL,
			VersionInfo: admin.ReleaseVersion,
			HTTPClient: &http.Client{
				Timeout:   admin.DefaultHTTPTimeOutDuration,
				Transport: provider,
			},
		},
	}, nil
}

// The Go admin client does not expose the bulk topic permission APIs. Use
// those body-based endpoints for slash-containing roles because the client's
// single-topic request builder loses the escaped slash in the role segment.
// A nil actions slice denotes a revoke; a grant always includes actions.
func postTopicPermission(client admin.Client, topic, role string, actions []utils.AuthAction) error {
	c, ok := client.(*topicPermissionsClient)
	if !ok {
		return fmt.Errorf("bulk topic permissions require the operator's Pulsar admin client")
	}
	endpoint := "/admin/v2/namespaces/revokePermissionsOnTopics"
	var actionNames *[]string
	if actions != nil {
		endpoint = "/admin/v2/namespaces/grantPermissionsOnTopics"
		names := make([]string, 0, len(actions))
		for _, action := range actions {
			names = append(names, action.String())
		}
		actionNames = &names
	}
	return c.rest.Post(endpoint, []struct {
		Topic   string    `json:"topic"`
		Role    string    `json:"role"`
		Actions *[]string `json:"actions,omitempty"`
	}{{Topic: topic, Role: role, Actions: actionNames}})
}
