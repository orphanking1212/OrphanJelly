import React from 'react';
import { AppRegistry, LogBox } from 'react-native';
import { App } from './src/App';
import { name } from './app.json';

LogBox.ignoreAllLogs();
AppRegistry.registerComponent(name, () => () => React.createElement(App));
