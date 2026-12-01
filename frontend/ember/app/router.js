import EmberRouter from '@embroider/router';
import config from 'brasa-viva-ember/config/environment';

export default class Router extends EmberRouter {
  location = config.locationType;
  rootURL = config.rootURL;
}

Router.map(function () {
  this.route('admin');
  this.route('account');
});
