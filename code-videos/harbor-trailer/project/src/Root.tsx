import React from 'react';
import {Composition} from 'remotion';
import {Opening, Trailer} from './Film';
import {DrivingNotes} from './DrivingNotes';

export const Root: React.FC = () => (
  <>
    <Composition id="Opening" component={Opening} width={1920} height={1080} fps={30} durationInFrames={120} />
    <Composition id="Trailer" component={Trailer} width={1920} height={1080} fps={30} durationInFrames={720} />
    <Composition id="DrivingNotes" component={DrivingNotes} defaultProps={{language: 'zh'}} width={1920} height={1080} fps={30} durationInFrames={720} />
  </>
);
